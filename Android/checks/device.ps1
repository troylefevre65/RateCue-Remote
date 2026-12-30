# SPDX-License-Identifier: GPL-3.0-only
#
# What the checks in this folder have in common: the device that is tried, who is at it, the app's
# screens, and the results. It is not run by itself. A check has the parameters Target, Serial, Out
# and Only, names its parts in $checks, and then reads this in.
#
# Nothing here plays anything. A tap is sent only to the app, with the device awake and open, and on
# a device that somebody can have in hand only while nobody else touches it.

$sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { "$env:LOCALAPPDATA\Android\Sdk" }
$adb = Join-Path $sdk "platform-tools\adb.exe"
if (-not (Test-Path $adb)) { throw "adb is not under $sdk. ANDROID_HOME names the Android SDK." }
$app = "org.ratecue.remote"

# The names of several checks come from another shell as one word with commas in it.
$Only = @($Only -split "[,\s]+" | Where-Object { $_ })
$unknown = @($Only | Where-Object { $checks -notcontains $_ })
if ($unknown.Count -gt 0) { throw "There is no check named $($unknown -join ' or '). There are $($checks -join ', ')." }
function Wanted([string]$name) { $Only.Count -eq 0 -or $Only -contains $name }

# ---- the device ----------------------------------------------------------------------------

# True for a device that somebody can have in hand.
$real = $Target -ne "emulator"

# From this many dp on the shorter side of its screen, the app takes a device for a tablet. The
# border is the app's own, in Arrangement.kt.
$tabletFrom = 510

# The shorter side of a device's screen in dp, or nothing. The size and the density that were chosen
# for it are said after the ones it was made with.
function Get-ShortSide([string[]]$device) {
    $said = (& $adb @device shell "wm size; wm density" 2>$null) -join " "
    $sizes = [regex]::Matches($said, "(\d+)x(\d+)")
    $densities = [regex]::Matches($said, "density: (\d+)")
    if ($sizes.Count -eq 0 -or $densities.Count -eq 0) { return $null }
    $size = $sizes[$sizes.Count - 1]
    [Math]::Min([int]$size.Groups[1].Value, [int]$size.Groups[2].Value) * 160 / [int]$densities[$densities.Count - 1].Groups[1].Value
}

# What adb is told to reach the device by. A phone and a tablet can be on USB together, and are told
# apart by their size. adb knows each by its serial number, which is written nowhere.
function Select-Device {
    if (-not $real) { return @("-s", $Serial) }
    $until = (Get-Date).AddSeconds(15)
    while ($true) {
        $usb = @(& $adb devices 2>$null | ForEach-Object { if ($_ -match "^(\S+)\s+(device|unauthorized)$" -and $Matches[1] -notmatch "^emulator-\d+$|:\d+$") { [pscustomobject]@{ Id = $Matches[1]; Open = $Matches[2] -eq "device" } } })
        $fits = @($usb | Where-Object { $_.Open } | Where-Object { $side = Get-ShortSide "-s", $_.Id; $side -and $Target -eq $(if ($side -ge $tabletFrom) { "tablet" } else { "phone" }) })
        if ($fits.Count -gt 1) { throw "There is more than one $Target on USB. Leave there the one that is to be tried." }
        if ($fits.Count -eq 1) { if ($usb.Count -eq 1) { return "-d" } else { return "-s", $fits[0].Id } }
        if ((Get-Date) -ge $until) { break }
        Start-Sleep -Seconds 1
    }
    $why = if (@($usb | Where-Object { -not $_.Open }).Count -gt 0) { " A device there does not allow this computer yet, and asks for it on its screen." } elseif ($usb.Count -gt 0) { " What is there is not a $Target by its size." }
    throw "No $Target is on USB.$why"
}
[string[]]$sel = Select-Device

# A command on the device. adb's own complaints name a device by its serial number, and are not passed on.
function Sh([string]$command) { & $adb @sel shell $command 2>$null }

function Assert-There {
    if ((& $adb @sel get-state 2>$null) -ne "device") { throw "STOP: the device is not there. A USB link that drops comes back by itself, and the run can then be started again." }
}

# The device's own clock, in the form its log has.
function Get-Stamp { ((Sh "date '+%m-%d %H:%M:%S.000'") -join "").Trim() }

# The size of the screen as it is held now, in pixels.
function Get-Size {
    if (((Sh "dumpsys window displays | grep cur=") -join " ") -match "cur=(\d+)x(\d+)") { return [pscustomobject]@{ Wide = [int]$Matches[1]; High = [int]$Matches[2] } }
    Assert-There
    throw "The device did not say how large its screen is."
}

# How many pixels a dp has, or 0 when the device does not say.
$script:density = $null
function Get-Density {
    if ($null -eq $script:density) { $script:density = if (((Sh "wm density") -join " ") -match "(\d+)\D*$") { [int]$Matches[1] / 160 } else { 0 } }
    $script:density
}

# ---- who is at the device ------------------------------------------------------------------

# The run's own last touch: by the device's clock as it says when it was last in use, and by this computer's.
$script:mine = -1
$script:mineAt = $null

# When the device was last in use, or nothing where it does not say. An older Android says it once.
# A newer one says it for each group of screens, and in other letters.
function Get-Touch {
    $last = $null
    foreach ($line in @(Sh "dumpsys power | grep -i lastUserActivityTime=")) {
        if ($line -match "(?i)lastUserActivityTime=(\d+) \((\d+) ms ago\)" -and (-not $last -or [long]$Matches[1] -gt $last.At)) { $last = [pscustomobject]@{ At = [long]$Matches[1]; Ago = [long]$Matches[2] } }
    }
    $last
}

function Set-Mine {
    $script:mineAt = Get-Date
    Start-Sleep -Milliseconds 300
    $touch = Get-Touch
    $script:mine = if ($touch) { $touch.At } else { -1 }
}

# True when a finger, and not adb, touched the screen in the last twenty seconds. The system lists the
# last touches. One sent by adb has no device of its own. From Android 11 on, a device as it is sold
# says no more of a touch than how long ago it was, and one that is more recent than the run's own
# last is then somebody's. When there is no list to read, it is taken that somebody did.
function Test-Finger {
    $since = if ($script:mineAt) { [Math]::Min(20000, ((Get-Date) - $script:mineAt).TotalMilliseconds) } else { 20000 }
    $recent = @(Sh "dumpsys input | grep -A14 RecentQueue")
    if ($recent.Count -eq 0) { return $true }
    foreach ($line in $recent) {
        if ($line -notmatch "MotionEvent.*\bage=([\d.]+)ms") { continue }
        $age = [double]$Matches[1]
        if ($line -match "deviceId=(-?\d+)") { if ([int]$Matches[1] -ge 0 -and $age -lt 20000) { return $true } }
        elseif ($age -lt $since) { return $true }
    }
    $false
}

# Which of the app's screens is in front, or nothing.
function Get-Front {
    # An older Android says it among the windows, and a newer one among the displays.
    $front = (Sh "(dumpsys window windows; dumpsys window displays) | grep mCurrentFocus") -join ""
    if ($front -match "$([regex]::Escape($app))/$([regex]::Escape($app))\.(\w+)") { $Matches[1] }
}

function Test-Open {
    $power = (Sh "dumpsys power | grep mWakefulness=") -join ""
    $guard = (Sh "dumpsys window policy | grep -E 'isStatusBarKeyguard=|^ *showing='") -join " "
    ($power -match "mWakefulness=Awake") -and ($guard -notmatch "(isStatusBarKeyguard|\bshowing)=true")
}

# Stops the run rather than send a tap while somebody else has the device, or to the wrong screen.
# With "any" it is enough that one of the app's screens is in front.
function Assert-Safe([string]$front) {
    Assert-There
    if ($real) {
        $touch = Get-Touch
        # The time of the last use also moves when the USB link drops and comes back, so a finger is looked for.
        if ((-not $touch -or ($touch.At -ne $script:mine -and $touch.Ago -lt 20000)) -and (Test-Finger)) { throw "STOP: somebody touched the device$(if ($touch) { " $([int]($touch.Ago / 1000)) s ago" }). No tap was sent." }
    }
    if (-not (Test-Open)) { throw "STOP: the device is asleep or its lock screen is up." }
    if (-not $front) { return }
    $now = Get-Front
    if ($front -eq "any") { if (-not $now) { throw "STOP: the app was to be in front, and it is not." } }
    elseif ($now -ne $front) { throw "STOP: $front was to be in front, and it is $(if ($now) { $now } else { 'not the app' })." }
}

function Set-Awake { Sh "input keyevent KEYCODE_WAKEUP" | Out-Null; Set-Mine }

# True when the device was asleep or locked, and is not any longer.
function Wake {
    if (Test-Open) { return $false }
    Sh "input keyevent KEYCODE_WAKEUP" | Out-Null
    Start-Sleep -Seconds 1
    Sh "wm dismiss-keyguard" | Out-Null
    Start-Sleep -Seconds 2
    if (-not (Test-Open)) { Send-SwipeUp 0.78 0.21 300; Start-Sleep -Seconds 2 }
    Set-Mine
    if (-not (Test-Open)) { throw "STOP: the device did not open. It may ask for a code, which is its owner's." }
    $true
}

# ---- the screens ---------------------------------------------------------------------------

# Starts the app as a tap on its icon does. Until Dec 26, 2026 the checks started it by Android's
# "monkey", which has the device turn its screen by itself from then on, also where that was off.
#
# With -AsInstaller it starts as "Open" in Android's installer starts it, and as a store does. That
# one names the package too, and for this alone Android takes the icon for something new later on.
function Start-App([switch]$AsInstaller) {
    $way = if ($AsInstaller) { "-f 0x10000000 -n $app/.NowPlayingActivity $app" } else { "-f 0x10200000 -n $app/.NowPlayingActivity" }
    Sh "am start -a android.intent.action.MAIN -c android.intent.category.LAUNCHER $way" | Out-Null
    for ($i = 0; $i -lt 20 -and -not (Get-Front); $i++) { Start-Sleep -Milliseconds 500 }
    Set-Mine
    if (-not (Get-Front)) { throw "STOP: the app did not come to the front." }
}

# A finger drawn up the middle of the screen, from one share of its height to another.
function Send-SwipeUp([double]$from = 0.68, [double]$to = 0.26, [int]$takes = 250) {
    $size = Get-Size
    $x = [int]($size.Wide / 2)
    Sh "input swipe $x $([int]($size.High * $from)) $x $([int]($size.High * $to)) $takes" | Out-Null
}

# The screen in front as a screen reader has it: what stands on it, in words. It is nothing while
# the screen does not rest, as Now Playing does not while a track plays. The device keeps no copy.
function Get-Xml([int]$tries = 3) {
    for ($i = 0; $i -lt $tries; $i++) {
        $raw = (Sh "rm -f /sdcard/ui.xml; uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; cat /sdcard/ui.xml 2>/dev/null; rm -f /sdcard/ui.xml") -join ""
        if ($raw -match "<hierarchy") { $xml = [xml]$raw; Measure-Controls $xml; return $xml }
        Start-Sleep -Milliseconds 600
    }
    $null
}

function Get-Box($node) {
    if ($node -and $node.bounds -match "\[(\d+),(\d+)\]\[(\d+),(\d+)\]") {
        $l = [int]$Matches[1]; $t = [int]$Matches[2]; $r = [int]$Matches[3]; $b = [int]$Matches[4]
        [pscustomobject]@{ L = $l; T = $t; R = $r; B = $b; X = [int](($l + $r) / 2); Y = [int](($t + $b) / 2) }
    }
}

# Android asks for 48dp either way of whatever is tapped, and a screen reader needs words to say of
# it. Every screen the run reads is measured here as it comes by. What is kept is the name the app's
# code has for a control, and never what stands on it.
$script:controls = New-Object System.Collections.Generic.HashSet[string]
$script:tooSmall = New-Object System.Collections.Generic.HashSet[string]
$script:wordless = New-Object System.Collections.Generic.HashSet[string]

function Measure-Controls($xml) {
    $density = Get-Density
    if ($density -le 0) { return }
    # Android calls a list itself something to tap. What a finger taps there is a line of it.
    $tapped = "(@clickable='true' or contains(@class, 'SeekBar')) and not(contains(@class, 'ListView'))"
    foreach ($node in $xml.SelectNodes("//node[@package='$app' and @enabled='true' and $tapped]")) {
        $box = Get-Box $node
        if (-not $box) { continue }
        $list = $node.SelectSingleNode("ancestor::node[contains(@class, 'ListView') or contains(@class, 'ScrollView')][1]")
        $id = if ($node.'resource-id') { ([string]$node.'resource-id') -replace "^.*/", "" } elseif ($list) { "a line of a list" } else { ([string]$node.class) -replace "^.*\.", "" }
        $null = $script:controls.Add($id)
        if (-not $node.SelectSingleNode("descendant-or-self::node[@text!='' or @content-desc!='']")) { $null = $script:wordless.Add($id) }
        # What the edge of its list cuts is not small, only partly in sight.
        $room = if ($list) { Get-Box $list }
        if ($room -and ($box.T -le $room.T -or $box.B -ge $room.B)) { continue }
        $wide = ($box.R - $box.L) / $density
        $high = ($box.B - $box.T) / $density
        # A finger runs along the letters at a list's edge and does not aim at them. They are as narrow
        # as they are so that the mark at the end of each line, which is aimed at, has its room.
        if ($id -eq "letters") { continue }
        if ($wide -lt 47.5 -or $high -lt 47.5) { $null = $script:tooSmall.Add(("{0} is {1:0} by {2:0} dp" -f $id, $wide, $high)) }
    }
}

function Find-Id($xml, [string]$id) { if ($xml) { $xml.SelectSingleNode("//node[@resource-id='${app}:id/$id']") } }

# The words a view of the app has, or nothing.
function Get-Words($xml, [string]$id) { $node = Find-Id $xml $id; if ($node) { [string]$node.text } }

# The lines of the list on the screen. A line that opens has the mark for it. A line without is a song, and a tap plays it.
function Get-Rows($xml) {
    $list = Find-Id $xml "list"
    if (-not $list) { return @() }
    $box = Get-Box $list
    # A line is 48 dp high and more. One that the edge of the list cuts is given as high as what is in sight of it.
    $least = 40 * (Get-Density)
    foreach ($row in $list.ChildNodes) {
        $b = Get-Box $row
        if (-not $b) { continue }
        $title = $row.SelectSingleNode(".//node[@resource-id='${app}:id/row_title']")
        if (-not $title) { continue }
        [pscustomobject]@{
            Title = [string]$title.text
            Opens = [bool]$row.SelectSingleNode(".//node[@resource-id='${app}:id/row_opens']")
            More = Get-Box $row.SelectSingleNode(".//node[@resource-id='${app}:id/row_more']")
            Enabled = ($row.enabled -ne "false")
            Whole = ($b.T -ge $box.T -and $b.B -le $box.B -and ($b.B - $b.T) -ge $least)
            Box = $b
        }
    }
}

# The views of the screen in front, from the system's own listing of them: what the app's code calls
# each, where it is, and whether it is shown. It has no words. It is there at once, and also while a
# track plays. Each view's place is given within its parent, so its ancestors' places are added up.
function Get-Views {
    $top = @(Sh "dumpsys activity top")
    $at = $top | Select-String -Pattern "ACTIVITY $app/" | Select-Object -Last 1
    if (-not $at) { Assert-There; throw "The app has no screen on top." }
    $from = -1
    for ($i = $at.LineNumber; $i -lt $top.Count; $i++) { if ($top[$i] -match "View Hierarchy:") { $from = $i + 1; break } }
    if ($from -lt 0) { throw "The system listed no views." }
    $over = New-Object System.Collections.Generic.List[object]
    for ($i = $from; $i -lt $top.Count; $i++) {
        $line = $top[$i].TrimEnd()
        # An older Android puts an empty line after each view. The listing ends at a line that is not indented.
        if ($line -notmatch "^(\s+)\S+\{[0-9a-f]+ (\S)\S* \S+ (-?\d+),(-?\d+)-(-?\d+),(-?\d+)(?: #[0-9a-f]+ ([^\s}]+))?") { if ($line -match "^\S") { break } else { continue } }
        $said = $Matches
        $depth = $said[1].Length
        while ($over.Count -gt 0 -and $over[$over.Count - 1].Depth -ge $depth) { $over.RemoveAt($over.Count - 1) }
        $in = if ($over.Count -gt 0) { $over[$over.Count - 1] }
        $x = if ($in) { $in.L } else { 0 }
        $y = if ($in) { $in.T } else { 0 }
        $l = $x + [int]$said[3]; $t = $y + [int]$said[4]; $r = $x + [int]$said[5]; $b = $y + [int]$said[6]
        $view = [pscustomobject]@{
            Id = "$($said[7])" -replace "^app:id/", ""
            # A view is on the screen only with all that it is in.
            Shown = $said[2] -ceq "V" -and (-not $in -or $in.Shown)
            L = $l; T = $t; R = $r; B = $b; X = [int](($l + $r) / 2); Y = [int](($t + $b) / 2)
            Depth = $depth; In = $in
        }
        $over.Add($view)
        $view
    }
}

# The first view of this name that is shown, or nothing. On a tablet two sides can have one of the same name each, and $side says which is meant.
function Find-View($views, [string]$id, [string]$side = "") {
    foreach ($view in $views) {
        if ($view.Id -ne $id -or -not $view.Shown) { continue }
        if (-not $side) { return $view }
        for ($in = $view.In; $in; $in = $in.In) { if ($in.Id -eq $side) { return $view } }
    }
}

# Where a view of the screen in front is.
function Get-TopBox([string]$id) {
    $view = Find-View (Get-Views) $id
    if (-not $view) { throw "No view named $id on the screen in front." }
    $view
}

function Send-Tap($box, [string]$front, [double]$wait = 2) {
    if (-not $box) { throw "Nothing to tap: the control was not on the screen." }
    Assert-Safe $front
    Sh "input tap $($box.X) $($box.Y)" | Out-Null
    Set-Mine
    Start-Sleep -Milliseconds ([int]($wait * 1000))
}

function Get-Stack {
    @(Sh "dumpsys activity activities | grep -E 'Hist +#' | grep $app" | ForEach-Object { if ($_ -match "$app/\.(\w+)") { $Matches[1] } })
}

# True where the screen in front has a step of its own to go back by, as a tablet's one screen has: a
# list or an album that is open, the library in the place of Now Playing, or Up Next.
function Test-Step {
    $views = Get-Views
    foreach ($id in "part_title", "album_title", "up_next") { if (Find-View $views $id) { return $true } }
    (Find-View $views "tablet_library") -and -not (Find-View $views "tablet_playing")
}

function Send-Back([double]$wait = 1.5) {
    Assert-Safe "any"
    if (@(Get-Stack).Count -lt 2 -and -not (Test-Step)) { throw "STOP: one screen of the app is open and nothing in it, and Back would leave the app." }
    Sh "input keyevent KEYCODE_BACK" | Out-Null
    Set-Mine
    Start-Sleep -Milliseconds ([int]($wait * 1000))
}

# The keyboard on the screen lies over the foot of a list, where a tap would land on its keys.
# Back takes it away, and is sent only while it is up: with no keyboard, Back leaves the screen.
# Whether the keyboard is on the screen. Once keys were pressed that no finger tapped there, as with a keyboard of the device's own and
# as this script types, Google's keyboard may be a small bar. That takes no room from the app, and leaves Back to it.
function Test-Keyboard {
    $said = (Sh "dumpsys input_method | grep -iE 'inputshown|contentTopInsets|mFullscreenMode'") -join " "
    if ($said -notmatch "(?i)InputShown=true") { return $false }
    $density = Get-Density
    if ($density -le 0 -or $said -match "mFullscreenMode=true" -or $said -notmatch "contentTopInsets=(\d+)") { return $true }
    ((Get-Size).High - [int]$Matches[1]) / $density -gt 120
}

function Hide-Keyboard {
    if (-not (Test-Keyboard)) { return }
    Assert-Safe $null
    Sh "input keyevent KEYCODE_BACK" | Out-Null
    Set-Mine
    Start-Sleep -Milliseconds 800
    if (Test-Keyboard) { throw "STOP: the keyboard stayed on the screen, over the list." }
}

# Back to Now Playing with nothing over it. Where a tablet has the library beside it, that is with nothing open there.
function Show-NowPlaying {
    for ($i = 0; $i -lt 8; $i++) {
        $front = Get-Front
        if (-not $front) { throw "STOP: the app is not in front." }
        if ($front -eq "NowPlayingActivity" -and @(Get-Stack).Count -le 1) {
            $views = Get-Views
            if (-not (Find-View $views "tablet_library")) { return }
            if ((Find-View $views "tablet_playing") -and -not (Find-View $views "part_title") -and -not (Find-View $views "album_title")) { return }
        }
        Send-Back 1.2
    }
    throw "STOP: Now Playing was not reached."
}

function Open-Settings {
    if ((Get-Front) -eq "SettingsActivity") { return }
    if ((Get-Front) -ne "NowPlayingActivity") { Show-NowPlaying }
    $views = Get-Views
    # In the library's place a small tablet has no way to Settings. Where the two are on show together, the way is over them.
    if (-not (Find-View $views "settings") -and -not (Find-View $views "tablet_settings")) { Show-NowPlaying; $views = Get-Views }
    $way = Find-View $views "settings"
    if (-not $way) { $way = Find-View $views "tablet_settings" }
    Send-Tap $way "NowPlayingActivity" 2
    if ((Get-Front) -ne "SettingsActivity") { throw "Settings did not open." }
}

# What Settings says, as the label and the words of each of its lines. It is read a screen at a time,
# down to the line that is looked for or to where nothing new is said, and at most this many screens of it.
function Read-Settings([int]$screens = 2, [string]$for = "") {
    Open-Settings
    $said = @{}
    for ($screen = 1; $screen -le $screens; $screen++) {
        $before = $said.Count
        $xml = Get-Xml
        if ($xml) {
            foreach ($node in $xml.SelectNodes("//node[@content-desc!='']")) {
                $desc = [string]$node.'content-desc'
                $cut = $desc.IndexOf(": ")
                if ($cut -gt 0) { $said[$desc.Substring(0, $cut)] = $desc.Substring($cut + 2) }
            }
            $link = Get-Words $xml "link"
            if ($link) { $said["link"] = $link }
        }
        if ($screen -eq $screens -or ($for -and $said[$for]) -or ($screen -gt 1 -and $said.Count -eq $before)) { break }
        Assert-Safe "SettingsActivity"
        Send-SwipeUp
        Set-Mine
        Start-Sleep -Milliseconds 900
    }
    Send-Back 1.5
    $said
}

# ---- the stand-in ---------------------------------------------------------------------------

# Has the stand-in do something: a line for each command, in the file that it follows.
function Tell([string[]]$lines) { [System.IO.File]::AppendAllText($Commands, (($lines -join "`n") + "`n")) }

# ---- the library and its lists --------------------------------------------------------------

# A check that goes through the library has $state, whose sought is the word that it left in the
# search field, and nothing while the field is empty. shots counts its pictures.

# The lines of the list on the screen, by the views they are made of. They have no names.
function Get-Lines($views) {
    $list = Find-View $views "list"
    if (-not $list) { return }
    $line = $null
    $within = $false
    foreach ($view in $views) {
        if ([object]::ReferenceEquals($view, $list)) { $within = $true; continue }
        if (-not $within) { continue }
        if ($view.Depth -le $list.Depth) { break }
        if ([object]::ReferenceEquals($view.In, $list)) {
            if ($line -and $line.Named) { $line }
            $line = [pscustomobject]@{ Title = $null; Named = $false; Opens = $false; More = $false; Whole = $view.Shown -and $view.T -ge $list.T -and $view.B -le $list.B; Box = $view }
        } elseif ($line -and $view.Shown) {
            switch ($view.Id) { "row_title" { $line.Named = $true } "row_opens" { $line.Opens = $true } "row_more" { $line.More = $true } }
        }
    }
    if ($line -and $line.Named) { $line }
}

# Waits for lines in the list on the screen, with no word over them such as that a search is on its way. It reads no words, and so is quick.
function Wait-Lines([double]$seconds = 25) {
    $until = (Get-Date).AddSeconds($seconds)
    while ((Get-Date) -lt $until) {
        $views = @(Get-Views)
        if (@(Get-Lines $views).Count -gt 0 -and -not (Find-View $views "status")) { return }
        Start-Sleep -Milliseconds 300
    }
}

# How many there are of something, in words.
function Get-Count([int]$count, [string]$of) { "$count $of$(if ($count -ne 1) { 's' })" }

function Save-Shot([string]$name) {
    if (-not $Shots) { return }
    $state.shots++
    Sh "screencap -p /sdcard/rcr-check.png" | Out-Null
    & $adb @sel pull /sdcard/rcr-check.png (Join-Path $Out ("{0:00}-{1}.png" -f $state.shots, $name)) 2>&1 | Out-Null
    Sh "rm -f /sdcard/rcr-check.png" | Out-Null
}

# A finger drawn up the list on the screen. It moves the list by about half of what is in sight of it, and taps nothing.
function Move-List {
    $list = Get-TopBox "list"
    Assert-Safe "any"
    $high = $list.B - $list.T
    Sh "input swipe $($list.X) $([int]($list.T + $high * 0.8)) $($list.X) $([int]($list.T + $high * 0.3)) 600" | Out-Null
    Set-Mine
    Start-Sleep -Milliseconds 900
}

# Whether the app asks something in a window over its screen. Each such question can be left with nothing chosen.
function Test-Asked { $xml = Get-Xml; [bool]($xml -and $xml.SelectSingleNode("//node[@package='$app' and @resource-id='android:id/button2']")) }

function Open-Library {
    if (Find-View (Get-Views) "places") { return }
    Send-Tap (Get-TopBox "library") "any" 1
    for ($i = 0; $i -lt 6; $i++) { if (Find-View (Get-Views) "places") { return }; Start-Sleep -Milliseconds 400 }
    throw "STOP: the library did not open."
}

function Open-Place([string]$id) { Open-Library; Send-Tap (Get-TopBox $id) "any" 0.6 }

function Search-For([string]$word) {
    if ($state.sought) { Clear-Search }
    Send-Tap (Get-TopBox "search") "any" 0.6
    Assert-Safe "any"
    $state.sought = $word
    Sh "input text $word" | Out-Null
    # Enter sends the search at once, and the app puts its keyboard away.
    Sh "input keyevent KEYCODE_ENTER" | Out-Null
    Set-Mine
    Start-Sleep -Milliseconds 500
    Hide-Keyboard
}

function Clear-Search {
    $clear = Find-View (Get-Views) "search_clear"
    if ($clear) { Send-Tap $clear "any" 0.6; Hide-Keyboard }
    $state.sought = ""
}

# The number of the app's process, or nothing while it has none. An older Android lists all of them for "ps", and a newer one for "ps -A".
# Android's "pidof" is not asked: that of Android 6 lists every process there is, whatever name it is given.
function Get-AppProcess {
    foreach ($line in @(Sh "(ps; ps -A) 2>/dev/null | grep $app")) { if ($line -match "^\S+\s+(\d+)\s.*\s$([regex]::Escape($app))\s*$") { return $Matches[1] } }
}

# ---- the results ---------------------------------------------------------------------------

$script:results = New-Object System.Collections.Generic.List[object]
function Add-Result([string]$name, [string]$result, [string]$detail) {
    $script:results.Add([pscustomobject]@{ Check = $name; Result = $result; Detail = $detail })
    "{0,-5} {1}: {2}" -f $result, $name, $detail | Write-Host
}

# What a finger has to hit, by the screens the run has read. It reads none of its own.
function Add-Controls {
    $amiss = @()
    if ($script:tooSmall.Count -gt 0) { $amiss += "less than 48 dp: $(@($script:tooSmall | Sort-Object) -join ', ')" }
    if ($script:wordless.Count -gt 0) { $amiss += "no words for a screen reader: $(@($script:wordless | Sort-Object) -join ', ')" }
    if ($script:controls.Count -eq 0) { Add-Result "controls" "SKIP" "no screen was read, or the device does not say how fine it is" }
    elseif ($amiss.Count -gt 0) { Add-Result "controls" "FAIL" ($amiss -join "; ") }
    else { Add-Result "controls" "PASS" "each of the $($script:controls.Count) kinds of control on the run's screens is at least 48 dp either way and has words" }
}

New-Item -ItemType Directory -Force $Out | Out-Null
