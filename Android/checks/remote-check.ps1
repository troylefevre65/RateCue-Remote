# SPDX-License-Identifier: GPL-3.0-only
#
# Runs the app through what a listener does with it and says of each thing whether it was seen to
# work: the connection, a search of Apple Music, a song it found, chosen, an artist it found,
# opened on its albums, the playlists, a playlist shuffled, a track that ends going on to another,
# a playlist played in its own order, a track put next and looked for in Up Next, the transport, and
# Up Next on Now Playing. And of every screen it comes by: whether a finger can hit what is there.
#
#   remote-check.ps1 -Target emulator     an emulator, against the stand-in on this computer
#   remote-check.ps1 -Target phone        the phone on USB, against the helper it is paired with
#
# ON A PHONE THIS PLAYS MUSIC where the helper's Mac plays it, for some minutes, and puts a
# playlist of the library in the place of what Music had. It ends with Music paused. It is run at
# the owner's word. When Music is playing as it starts, it stops there and changes nothing, unless
# -EvenIfPlaying is given.
#
# It taps the app as a finger does, by adb, and judges by the app's own log, which a build made
# for trying the app out writes, and by what the screens say. No name of a track, an album or a
# playlist is written to the results: a name is compared where it is read and then let go.
param(
    [ValidateSet("emulator", "phone")][string]$Target = "emulator",
    [string]$Serial = "emulator-5554",
    # Where the app's log and the results are written. The log of a run on a phone has the helper's
    # own words, which can name what was chosen, so this is outside the repository unless it is given.
    [string]$Out = (Join-Path ([System.IO.Path]::GetTempPath()) "ratecue-remote-check"),
    # Which checks to run, by their short names: connects, search, search-play, artists, playlists,
    # playlist, shuffle, goes-on, in-order, play-next, transport, up-next, controls. All of them when
    # none is given. connects, search, artists, up-next and controls play nothing.
    [string[]]$Only = @(),
    # The word Apple Music is searched for. It goes to the helper and from there to Apple's search.
    [ValidatePattern("^[a-z]{2,20}$")][string]$Search = "blue",
    # The word artists are searched for. The same word when none is given, and on an emulator a word
    # that is in a name the stand-in has.
    [ValidatePattern("^[a-z]{0,20}$")][string]$Artist = "",
    # Leaves the app as it is found, with no fresh start. The checks of the connection then go by Settings alone.
    [switch]$NoRestart,
    # Sends the device to sleep at the end, also when it was awake at the start.
    [switch]$SleepAfter,
    # Runs also when Music is playing at the start. What it was playing is then lost.
    [switch]$EvenIfPlaying,
    # How the plain Play is judged. "strict": the first track and then the second, as the stand-in's
    # Music plays. "loose": the list's order with tracks passed over, as a Music does that cannot play
    # every track of a real library. Loose on a phone and strict on an emulator, unless it is given.
    [ValidateSet("", "strict", "loose")][string]$Order = "",
    # Keeps a picture of the Apple Music list as it stands before the search, beside the results.
    # On a phone its foot can name what plays, so it is not for the repository.
    [switch]$Shots
)
$ErrorActionPreference = "Stop"
$sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { "$env:LOCALAPPDATA\Android\Sdk" }
$adb = Join-Path $sdk "platform-tools\adb.exe"
if (-not (Test-Path $adb)) { throw "adb is not under $sdk. ANDROID_HOME names the Android SDK." }
[string[]]$sel = if ($Target -eq "phone") { "-d" } else { "-s", $Serial }
$app = "org.ratecue.remote"
$onPhone = $Target -eq "phone"
New-Item -ItemType Directory -Force $Out | Out-Null

function Sh([string]$command) { & $adb @sel shell $command }

# ---- the app's log -------------------------------------------------------------------------

# A device's log is short and other programs fill it: on the phone, lines were lost within a
# minute. So the app's lines are also read as they are written, by an adb that stays for the length
# of the run, and every look at the log is kept here.
$script:log = New-Object System.Collections.Generic.List[object]
$script:logKeys = New-Object System.Collections.Generic.HashSet[string]
$script:stream = $null
$script:streamParts = New-Object System.Collections.Generic.List[string]

# The adb that follows the log leaves when the USB link drops, so it is looked for at every reading and started again.
function Start-Stream {
    if ($script:stream -and -not $script:stream.HasExited) { return }
    $part = Join-Path $Out ("app-log-part-{0}.txt" -f ($script:streamParts.Count + 1))
    $arguments = $sel + @("logcat", "-b", "main", "-v", "time", "-T", "1", "-s", "RateCueRemote:D")
    $script:stream = Start-Process -FilePath $adb -ArgumentList $arguments -RedirectStandardOutput $part -RedirectStandardError "$part.err" -WindowStyle Hidden -PassThru
    $script:streamParts.Add($part)
}

function Stop-Stream {
    if ($script:stream -and -not $script:stream.HasExited) { Stop-Process -Id $script:stream.Id -Force -ErrorAction SilentlyContinue }
    $script:stream = $null
}

function Sync-Log {
    Start-Stream
    $lines = @(& $adb @sel logcat -b main -d -v time -s RateCueRemote:D)
    foreach ($part in $script:streamParts) { if (Test-Path $part) { $lines += @(Get-Content $part) } }
    $added = $false
    foreach ($line in $lines) {
        if ($line -match "^(\d\d-\d\d \d\d:\d\d:\d\d\.\d+) D/RateCueRemote\(\s*\d+\): (.*)$") {
            if ($script:logKeys.Add($line)) { $script:log.Add([pscustomobject]@{ At = $Matches[1]; N = $script:log.Count; Text = $Matches[2] }); $added = $true }
        }
    }
    # Two sources, so a line can come after a later one. The list is kept in the order of the device's clock.
    if ($added) {
        $sorted = @($script:log | Sort-Object At, N)
        $script:log.Clear()
        foreach ($entry in $sorted) { $script:log.Add($entry) }
    }
}

# The device's own clock, in the form its log has.
function Get-Stamp { ((Sh "date '+%m-%d %H:%M:%S.000'") -join "").Trim() }

function Find-Log([string]$since, [string]$pattern) {
    Sync-Log
    $script:log | Where-Object { $_.At -ge $since -and $_.Text -match $pattern }
}

function Wait-Log([string]$since, [string]$pattern, [double]$seconds) {
    $until = (Get-Date).AddSeconds($seconds)
    $poked = Get-Date
    while ($true) {
        $found = @(Find-Log $since $pattern)
        if ($found.Count -gt 0) { return $found[0] }
        if ((Get-Date) -ge $until) { return $null }
        # A phone sleeps a minute after the last touch, and the app then leaves the helper.
        if (((Get-Date) - $poked).TotalSeconds -ge 20) { Set-Awake; $poked = Get-Date }
        Start-Sleep -Milliseconds 700
    }
}

# ---- who is at the device ------------------------------------------------------------------

$script:mine = -1

# An older Android says it once. A newer one says it for each group of screens, and in other letters.
function Get-Touch {
    $last = $null
    foreach ($line in @(Sh "dumpsys power | grep -i lastUserActivityTime=")) {
        if ($line -match "(?i)lastUserActivityTime=(\d+) \((\d+) ms ago\)" -and (-not $last -or [long]$Matches[1] -gt $last.At)) { $last = [pscustomobject]@{ At = [long]$Matches[1]; Ago = [long]$Matches[2] } }
    }
    if (-not $last) { throw "The device did not say when it was last touched." }
    $last
}

function Set-Mine { Start-Sleep -Milliseconds 300; $script:mine = (Get-Touch).At }

# True when a finger, and not adb, touched the screen in the last twenty seconds. A tap sent by adb
# has no device of its own. When the system's list of the last touches cannot be read, it is taken
# that somebody did.
function Test-Finger {
    $recent = Sh "dumpsys input | grep -A14 RecentQueue | grep -E 'MotionEvent|KeyEvent'"
    $read = 0
    foreach ($line in $recent) {
        if ($line -match "(Motion|Key)Event\(deviceId=(-?\d+).*age=([\d.]+)ms") {
            $read++
            $kind = $Matches[1]; $device = [int]$Matches[2]; $age = [double]$Matches[3]
            if ($kind -eq "Motion" -and $device -ge 0 -and $age -lt 20000) { return $true }
        }
    }
    $read -eq 0
}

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
function Assert-Safe([string]$front) {
    if ($onPhone) {
        $touch = Get-Touch
        # The time of the last touch also moves when the USB link drops and comes back, so a finger is looked for.
        if ($touch.At -ne $script:mine -and $touch.Ago -lt 20000 -and (Test-Finger)) { throw "STOP: somebody touched the phone $([int]($touch.Ago / 1000)) s ago. No tap was sent." }
    }
    if (-not (Test-Open)) { throw "STOP: the device is asleep or its lock screen is up." }
    $now = Get-Front
    if ($front -and $now -ne $front) { throw "STOP: $front was to be in front, and it is $(if ($now) { $now } else { 'not the app' })." }
}

function Set-Awake { Sh "input keyevent KEYCODE_WAKEUP" | Out-Null; Set-Mine }

function Wake {
    if (Test-Open) { return $false }
    Sh "input keyevent KEYCODE_WAKEUP" | Out-Null
    Start-Sleep -Seconds 1
    Sh "wm dismiss-keyguard" 2>&1 | Out-Null
    Start-Sleep -Seconds 2
    if (-not (Test-Open)) { Sh "input swipe 540 1500 540 400 300" | Out-Null; Start-Sleep -Seconds 2 }
    Set-Mine
    if (-not (Test-Open)) { throw "STOP: the device did not open. It may ask for a code, which is its owner's." }
    $true
}

# ---- the screens ---------------------------------------------------------------------------

function Get-Xml([int]$tries = 3) {
    for ($i = 0; $i -lt $tries; $i++) {
        $raw = (Sh "rm -f /sdcard/ui.xml; uiautomator dump /sdcard/ui.xml >/dev/null 2>&1; cat /sdcard/ui.xml 2>/dev/null") -join ""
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
$script:density = $null
$script:controls = New-Object System.Collections.Generic.HashSet[string]
$script:tooSmall = New-Object System.Collections.Generic.HashSet[string]
$script:wordless = New-Object System.Collections.Generic.HashSet[string]

function Measure-Controls($xml) {
    if ($null -eq $script:density) { $script:density = if (((Sh "wm density") -join " ") -match "(\d+)\D*$") { [int]$Matches[1] / 160 } else { 0 } }
    if ($script:density -le 0) { return }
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
        $wide = ($box.R - $box.L) / $script:density
        $high = ($box.B - $box.T) / $script:density
        if ($wide -lt 47.5 -or $high -lt 47.5) { $null = $script:tooSmall.Add(("{0} is {1:0} by {2:0} dp" -f $id, $wide, $high)) }
    }
}

function Find-Id($xml, [string]$id) { if ($xml) { $xml.SelectSingleNode("//node[@resource-id='${app}:id/$id']") } }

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

function Send-Back([double]$wait = 1.5) {
    Assert-Safe $null
    if (-not (Get-Front)) { throw "STOP: the app is not in front, and Back was not sent." }
    if (@(Get-Stack).Count -lt 2) { throw "STOP: one screen of the app is open, and Back would leave the app." }
    Sh "input keyevent KEYCODE_BACK" | Out-Null
    Set-Mine
    Start-Sleep -Milliseconds ([int]($wait * 1000))
}

# Where a view of the screen in front is, from the system's listing of that screen's views. Now
# Playing gives uiautomator nothing while a track plays: its position moves, and the screen never
# rests. Each view's place is given within its parent, so its ancestors' places are added up.
function Get-TopBox([string]$id) {
    $top = Sh "dumpsys activity top"
    $at = ($top | Select-String -Pattern "ACTIVITY $app/" | Select-Object -Last 1)
    if (-not $at) { throw "The app has no screen on top." }
    $lines = @($top | Select-Object -Skip $at.LineNumber)
    $from = -1
    for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -match "View Hierarchy:") { $from = $i + 1; break } }
    if ($from -lt 0) { throw "The system listed no views." }
    $stack = New-Object System.Collections.Generic.List[object]
    for ($i = $from; $i -lt $lines.Count; $i++) {
        $line = $lines[$i].TrimEnd()
        # An older Android puts an empty line after each view. The listing ends at a line that is not indented.
        if ($line -notmatch "^(\s+)\S+\{[0-9a-f]+ \S+ \S+ (-?\d+),(-?\d+)-(-?\d+),(-?\d+)(?: #[0-9a-f]+ (\S+))?") { if ($line -match "^\S") { break } else { continue } }
        $depth = $Matches[1].Length
        $view = [pscustomobject]@{ Depth = $depth; L = [int]$Matches[2]; T = [int]$Matches[3]; R = [int]$Matches[4]; B = [int]$Matches[5]; Id = $Matches[6] }
        while ($stack.Count -gt 0 -and $stack[$stack.Count - 1].Depth -ge $depth) { $stack.RemoveAt($stack.Count - 1) }
        $stack.Add($view)
        if ($view.Id -eq "app:id/$id}" -or $view.Id -eq "app:id/$id") {
            $x = 0; $y = 0
            for ($k = 0; $k -lt $stack.Count - 1; $k++) { $x += $stack[$k].L; $y += $stack[$k].T }
            $l = $x + $view.L; $t = $y + $view.T; $r = $x + $view.R; $b = $y + $view.B
            return [pscustomobject]@{ L = $l; T = $t; R = $r; B = $b; X = [int](($l + $r) / 2); Y = [int](($t + $b) / 2) }
        }
    }
    throw "No view named $id on the screen in front."
}

# The keyboard on the screen lies over the foot of a list, where a tap would land on its keys.
# Back takes it away, and is sent only while it is up: with no keyboard, Back leaves the screen.
function Test-Keyboard { ((Sh "dumpsys input_method | grep -i inputshown") -join "") -match "(?i)InputShown=true" }

function Hide-Keyboard {
    if (-not (Test-Keyboard)) { return }
    Assert-Safe $null
    Sh "input keyevent KEYCODE_BACK" | Out-Null
    Set-Mine
    Start-Sleep -Milliseconds 800
    if (Test-Keyboard) { throw "STOP: the keyboard stayed on the screen, over the list." }
}

# Back to Now Playing with nothing over it.
function Show-NowPlaying {
    for ($i = 0; $i -lt 8; $i++) {
        $front = Get-Front
        $stack = @(Get-Stack)
        if ($front -eq "NowPlayingActivity" -and $stack.Count -le 1) { return }
        if (-not $front) { throw "STOP: the app is not in front." }
        Send-Back 1.2
    }
    throw "STOP: Now Playing was not reached."
}

# What Settings says, as the label and the words of each of its lines.
function Read-Settings {
    if ((Get-Front) -ne "SettingsActivity") {
        if ((Get-Front) -ne "NowPlayingActivity") { Show-NowPlaying }
        Send-Tap (Get-TopBox "settings") "NowPlayingActivity" 2
        if ((Get-Front) -ne "SettingsActivity") { throw "Settings did not open." }
    }
    $said = @{}
    foreach ($pass in 0, 1) {
        $xml = Get-Xml
        if ($xml) {
            foreach ($node in $xml.SelectNodes("//node[@content-desc!='']")) {
                $desc = [string]$node.'content-desc'
                $cut = $desc.IndexOf(": ")
                if ($cut -gt 0) { $said[$desc.Substring(0, $cut)] = $desc.Substring($cut + 2) }
            }
            $link = $xml.SelectSingleNode("//node[@resource-id='${app}:id/link']")
            if ($link -and $link.text) { $said["link"] = [string]$link.text }
        }
        if ($pass -eq 0) { Assert-Safe "SettingsActivity"; Sh "input swipe 540 1300 540 500 250" | Out-Null; Set-Mine; Start-Sleep -Milliseconds 900 }
    }
    Send-Back 1.5
    $said
}

# Whether Music plays, by Settings: "Playing", "Paused", or its other words.
function Read-Player { (Read-Settings)["Music"] }

function Wait-Player([string]$wanted, [double]$seconds = 12) {
    $until = (Get-Date).AddSeconds($seconds)
    do { $now = Read-Player; if ($now -eq $wanted) { return $now } } while ((Get-Date) -lt $until)
    $now
}

# Which line of a list a track is, counted from one, by its name. Nothing when the list does not have it.
function Get-Place([string]$title, $rows) {
    $rows = @($rows)
    for ($i = 0; $i -lt $rows.Count; $i++) { if ($rows[$i].Title -eq $title) { return $i + 1 } }
    $null
}

# The lines of the list on the screen. A line that opens has the mark for it. A line without is a song, and a tap plays it.
function Get-Rows($xml) {
    $list = Find-Id $xml "list"
    if (-not $list) { return @() }
    $box = Get-Box $list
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
            Whole = ($b.T -ge $box.T -and $b.B -le $box.B -and ($b.B - $b.T) -ge 80)
            Box = $b
        }
    }
}

# The track the bar at the foot names, once it has stopped saying how a choice went.
function Read-Bar([double]$seconds = 22) {
    $until = (Get-Date).AddSeconds($seconds)
    do {
        $xml = Get-Xml
        $bar = Find-Id $xml "bar"
        $title = Find-Id $xml "bar_title"
        # While a choice is told, the bar's words are of the choice. They end with a full stop, and a track's do not.
        $words = Find-Id $xml "bar_words"
        $ofChoice = $words -and ([string]$words.text) -match "(\.|…)$"
        if ($title -and -not $ofChoice) { return [pscustomobject]@{ Title = [string]$title.text; Box = Get-Box $bar } }
        Start-Sleep -Milliseconds 1200
    } while ((Get-Date) -lt $until)
    if ($title) { [pscustomobject]@{ Title = [string]$title.text; Box = Get-Box $bar } } else { $null }
}

# How the helper last said Music's shuffle stands: "on", "off", or nothing when it has not said.
function Get-ShuffleWord {
    $last = @(Find-Log "00-00" "^music: the helper says Music's shuffle is (on|off)$") | Select-Object -Last 1
    if ($last) { $last.Text -replace ".* is ", "" }
}

# Waits for the helper's last word on Music's shuffle to be the one given. What its last word is then.
function Wait-ShuffleWord([string]$wanted, [double]$seconds) {
    $until = (Get-Date).AddSeconds($seconds)
    do { $word = Get-ShuffleWord; if ($word -eq $wanted) { break }; Start-Sleep -Milliseconds 700 } while ((Get-Date) -lt $until)
    $word
}

# Waits for the bar at the foot to name another track than the one given. The name, or nothing.
function Wait-OtherTrack([string]$before, [double]$seconds) {
    $began = Get-Date
    $poked = Get-Date
    while (((Get-Date) - $began).TotalSeconds -lt $seconds) {
        Sync-Log
        $title = Find-Id (Get-Xml 1) "bar_title"
        if ($title -and ([string]$title.text) -ne $before -and ([string]$title.text) -ne "") {
            # A choice that is being told has the choice's name there. A track's name stays when looked at again.
            Start-Sleep -Milliseconds 1500
            $again = Read-Bar 20
            if ($again -and $again.Title -ne $before) { return [pscustomobject]@{ Title = $again.Title; Seconds = [int]((Get-Date) - $began).TotalSeconds } }
        }
        if (((Get-Date) - $poked).TotalSeconds -ge 20) { Set-Awake; $poked = Get-Date }
        Start-Sleep -Milliseconds 900
    }
    $null
}

# From a list with the bar at its foot: over to Now Playing by the bar, one tap there, and back.
function Send-OnNowPlaying([string]$list, [scriptblock]$tap) {
    $bar = Read-Bar
    Send-Tap $bar.Box $list 2.5
    if ((Get-Front) -ne "NowPlayingActivity") { throw "STOP: the bar did not lead to Now Playing." }
    & $tap
    Send-Back 1.5
    if ((Get-Front) -ne $list) { throw "STOP: Back from Now Playing did not lead to the list." }
}

# From a list with the bar at its foot: the track is sent near its end, as a finger on the place
# in the track does, and then another track is waited for. Music goes on by itself, and nothing
# is sent for that.
function Send-ToTheEnd([string]$list, [double]$seconds = 80) {
    $before = (Read-Bar).Title
    Send-OnNowPlaying $list {
        $bar = Get-TopBox "position"
        $x = [int]($bar.L + ($bar.R - $bar.L) * 0.965)
        Send-Tap ([pscustomobject]@{ X = $x; Y = $bar.Y }) "NowPlayingActivity" 0.5
    }
    $other = Wait-OtherTrack $before $seconds
    [pscustomobject]@{ Before = $before; After = if ($other) { $other.Title }; Seconds = if ($other) { $other.Seconds } else { [int]$seconds } }
}

# With Music paused, what Now Playing says of the place in the track, in seconds.
function Read-Elapsed {
    $xml = Get-Xml
    $elapsed = Find-Id $xml "elapsed"
    if ($elapsed -and ([string]$elapsed.text) -match "^(\d+):(\d\d)$") { [int]$Matches[1] * 60 + [int]$Matches[2] } else { $null }
}

# ---- the results ---------------------------------------------------------------------------

$script:results = New-Object System.Collections.Generic.List[object]
function Add-Result([string]$name, [string]$result, [string]$detail) {
    $script:results.Add([pscustomobject]@{ Check = $name; Result = $result; Detail = $detail })
    "{0,-5} {1}: {2}" -f $result, $name, $detail | Write-Host
}
function Wanted([string]$name) { $Only.Count -eq 0 -or $Only -contains $name }

# The helper's answer to a choice, from the app's log: what was sent, and how it was answered.
function Wait-Choice([string]$since, [string]$kind, [double]$seconds = 25) {
    $sent = Wait-Log $since "^choice: $kind sent as request (\d+)" 6
    if (-not $sent) { return [pscustomobject]@{ Sent = $false; Id = $null; Answer = "the app sent nothing" } }
    $null = $sent.Text -match "request (\d+)"; $id = $Matches[1]
    $answer = Wait-Log $since "^choice: $kind, (accepted|refused|no answer|not sent)" $seconds
    [pscustomobject]@{ Sent = $true; Id = $id; Answer = if ($answer) { $answer.Text -replace "^choice: $kind, ", "" } else { "no line of an answer in $seconds s" } }
}

# ---- the run -------------------------------------------------------------------------------

$state = [ordered]@{ wasAwake = $true; playerAtStart = $null; playlistOpen = $false; rows = @(); stopped = $null }
# Whether the run has changed what Music plays. Until it has, Music is left as it was found.
$script:changed = $false
# The tracks of the playlist that were seen to play in this run, by name, and kept nowhere else.
$script:played = @()
$loose = if ($Order) { $Order -eq "loose" } else { $onPhone }
try {
    if ((& $adb @sel get-state 2>$null) -ne "device") { throw "STOP: the device is not there." }
    Start-Stream
    $state.wasAwake = -not (Wake)
    if ($onPhone -and (Test-Finger)) { throw "STOP: somebody is using the phone. Nothing was tapped." }

    if (-not $NoRestart) {
        # A fresh start, so that the log has the connection and how Music's shuffle and repeat stand.
        Sh "am force-stop $app" | Out-Null
        Start-Sleep -Milliseconds 500
    }
    $began = Get-Stamp
    if (-not (Get-Front)) {
        Sh "monkey -p $app -c android.intent.category.LAUNCHER 1" 2>&1 | Out-Null
        Set-Mine
        Start-Sleep -Seconds 4
    }
    if (-not (Get-Front)) { throw "STOP: the app did not come to the front." }
    Show-NowPlaying

    # 1. The connection.
    if (Wanted "connects") {
        $link = if ($NoRestart) { $null } else { Wait-Log $began "^link: the helper's version is (.*), its commit (.*)$" 20 }
        $said = Read-Settings
        $state.playerAtStart = $said["Music"]
        $connected = ([string]$said["link"]) -match "^Connected to"
        $detail = "helper's version $($said["Helper's version"]), commit $($said["Helper's commit"]); Music: $($said["Music"])"
        if ($connected -and ($NoRestart -or $link)) { Add-Result "connects" "PASS" $detail }
        elseif ($connected) { Add-Result "connects" "FAIL" "Settings says connected, and the log has no line of the connection. $detail" }
        else { Add-Result "connects" "FAIL" "Settings does not say connected: it says a state of its own, and Music: $($said["Music"])"; throw "STOP: no connection to the helper." }
    } else { $state.playerAtStart = Read-Player }
    $changing = @("search-play", "shuffle", "goes-on", "play-next", "in-order", "transport" | Where-Object { Wanted $_ })
    if ($state.playerAtStart -eq "Playing" -and $changing.Count -gt 0 -and -not $EvenIfPlaying) {
        throw "STOP: Music is playing. The run would put a playlist of its own in the place of what plays, so nothing was changed. With -EvenIfPlaying it runs all the same."
    }

    $shuffle = @(Find-Log $began "^music: the helper says Music's shuffle is (on|off)") | Select-Object -Last 1
    $repeat = @(Find-Log $began "^music: the helper says Music's repeat is (\w+)") | Select-Object -Last 1
    Write-Host ("      at the start: shuffle {0}, repeat {1}" -f $(if ($shuffle) { $shuffle.Text -replace ".* is ", "" } else { "not said" }), $(if ($repeat) { $repeat.Text -replace ".* is ", "" } else { "not said" }))

    # 2. The library.
    Send-Tap (Get-TopBox "library") "NowPlayingActivity" 2.5
    if ((Get-Front) -ne "LibraryActivity") { throw "STOP: the library did not open." }

    # 3. Apple Music: a search, which is what that list is for, and a song it found, chosen.
    if ((Wanted "search") -or (Wanted "search-play") -or (Wanted "artists")) {
        Send-Tap (Get-Box (Find-Id (Get-Xml) "place_apple_music")) "LibraryActivity" 2
        # What the place shows before anything is searched for: Home, or words. The helper is asked for Home, and may take its time.
        $words = ""
        $until = (Get-Date).AddSeconds(26)
        do {
            $xml = Get-Xml
            $status = Find-Id $xml "status"
            $words = if ($status) { [string]$status.text } else { "" }
            if ($words -notmatch "^Asking") { break }
            Start-Sleep -Seconds 1
        } while ((Get-Date) -lt $until)
        $before = if (-not $words) { "the place showed Home" } elseif ($words -match "^Search Apple Music") { "the place said how to search" } else { "the place led with other words than how to search: `"$words`"" }
        if ($Shots) {
            Sh "screencap -p /sdcard/rcr-check.png" | Out-Null
            & $adb @sel pull /sdcard/rcr-check.png (Join-Path $Out "apple-music-before-search.png") 2>&1 | Out-Null
            Sh "rm -f /sdcard/rcr-check.png" | Out-Null
        }
        Send-Tap (Get-Box (Find-Id $xml "kind_songs")) "LibraryActivity" 1
        Send-Tap (Get-Box (Find-Id $xml "search")) "LibraryActivity" 1
        Assert-Safe "LibraryActivity"
        $asked = Get-Date
        Sh "input text $Search" | Out-Null
        # What stands in the field, so that as many letters are taken away again at the end.
        $typed = $Search
        # Enter sends the search at once, and the app puts its keyboard away.
        Sh "input keyevent KEYCODE_ENTER" | Out-Null
        Set-Mine
        Start-Sleep -Milliseconds 800
        Hide-Keyboard
        $found = @()
        $until = (Get-Date).AddSeconds(25)
        do {
            $xml = Get-Xml
            $found = @(Get-Rows $xml | Where-Object { -not $_.Opens -and $_.Whole -and $_.Enabled })
            if ($found.Count -gt 0) { break }
            Start-Sleep -Seconds 1
        } while ((Get-Date) -lt $until)
        $took = [int][Math]::Ceiling(((Get-Date) - $asked).TotalSeconds)
        if (Wanted "search") {
            $said = Find-Id $xml "status"
            if ($found.Count -eq 0) { Add-Result "search" "FAIL" "a search of Apple Music for `"$Search`" brought no song in 25 s, and the place says: `"$(if ($said) { $said.text })`". Before the search, $before" }
            elseif ($words -and $words -notmatch "^Search Apple Music") { Add-Result "search" "FAIL" "a search for `"$Search`" brought $($found.Count) songs to the first screen, but before it $before" }
            else { Add-Result "search" "PASS" "a search of Apple Music for `"$Search`" brought $($found.Count) songs to the first screen within $took s. Before it, $before" }
        }
        if ((Wanted "search-play") -and $found.Count -gt 0) {
            $script:changed = $true
            $since = Get-Stamp
            Send-Tap $found[0].Box "LibraryActivity" 0.5
            $choice = Wait-Choice $since "play"
            if ($choice.Answer -ne "accepted") { Add-Result "search-play" "FAIL" "the first song found was chosen, and the helper's answer: $($choice.Answer)" }
            else {
                # The helper looks at what plays before it says so, and says a wrong track.
                $end = Wait-Log $since "^play: request $($choice.Id), (Playing|Failed)" 60
                if (-not $end) { Add-Result "search-play" "FAIL" "the first song found was chosen and accepted, and no word in a minute that it plays" }
                elseif ($end.Text -match "Failed") { Add-Result "search-play" "FAIL" "the first song found was chosen and accepted, then: $($end.Text -replace '^play: request \d+, ', '')" }
                else {
                    $bar = Read-Bar
                    $names = if ($bar -and $bar.Title -eq $found[0].Title) { "the bar names it" } else { "the bar names it in other words than the search did" }
                    Add-Result "search-play" "PASS" "the first song found was chosen, the helper says it plays, and $names"
                }
            }
        } elseif (Wanted "search-play") { Add-Result "search-play" "SKIP" "no song was found to choose" }
        # Artists, the third kind, found by the same word, and the first opened on its albums. It plays nothing.
        if (Wanted "artists") {
            $kind = Find-Id (Get-Xml) "kind_artists"
            if (-not $kind) { Add-Result "artists" "SKIP" "this build of the app has no artists among the kinds it searches for" }
            else {
                $word = if ($Artist) { $Artist } elseif ($onPhone) { $Search } else { "miles" }
                Send-Tap (Get-Box $kind) "LibraryActivity" 1
                if ($word -ne $typed) {
                    Send-Tap (Get-Box (Find-Id (Get-Xml) "search")) "LibraryActivity" 1
                    Assert-Safe "LibraryActivity"
                    Sh ("input keyevent KEYCODE_MOVE_END" + (" KEYCODE_DEL" * $typed.Length)) | Out-Null
                    Sh "input text $word" | Out-Null
                    $typed = $word
                    Sh "input keyevent KEYCODE_ENTER" | Out-Null
                    Set-Mine
                    Start-Sleep -Milliseconds 800
                    Hide-Keyboard
                }
                $asked = Get-Date
                $artists = @()
                $words = ""
                $until = (Get-Date).AddSeconds(25)
                do {
                    $xml = Get-Xml
                    $artists = @(Get-Rows $xml | Where-Object { $_.Opens -and $_.Whole -and $_.Enabled })
                    $status = Find-Id $xml "status"
                    $words = if ($status) { [string]$status.text } else { "" }
                    if ($artists.Count -gt 0 -or ($words -and $words -notmatch "^(Searching|Asking)")) { break }
                    Start-Sleep -Seconds 1
                } while ((Get-Date) -lt $until)
                $took = [int][Math]::Ceiling(((Get-Date) - $asked).TotalSeconds)
                if ($artists.Count -eq 0 -and $words -match "does not find artists yet") { Add-Result "artists" "SKIP" "the helper is one built before it found artists, and the app says so in plain words" }
                elseif ($artists.Count -eq 0 -and $words -match "^No artists were found") { Add-Result "artists" "SKIP" "Apple Music has no artist for `"$word`", so there was none to open" }
                elseif ($artists.Count -eq 0) { Add-Result "artists" "FAIL" "a search of Apple Music for artists by `"$word`" brought none in 25 s, and the place says: `"$words`"" }
                else {
                    Send-Tap $artists[0].Box "LibraryActivity" 2
                    if ((Get-Front) -ne "BrowseActivity") { Add-Result "artists" "FAIL" "$($artists.Count) artists were found within $took s, and the first did not open" }
                    else {
                        $albums = @()
                        $words = ""
                        $until = (Get-Date).AddSeconds(20)
                        do {
                            $xml = Get-Xml
                            $albums = @(Get-Rows $xml | Where-Object { $_.Opens -and $_.Whole -and $_.Enabled })
                            $status = Find-Id $xml "status"
                            $words = if ($status) { [string]$status.text } else { "" }
                            if ($albums.Count -gt 0 -or ($words -and $words -notmatch "^(Searching|Asking)")) { break }
                            Start-Sleep -Seconds 1
                        } while ((Get-Date) -lt $until)
                        $count = Find-Id $xml "part_count"
                        $counted = if ($count -and ([string]$count.text) -match "^\d+ albums?$") { [string]$count.text } else { "a number of albums it does not say" }
                        if ($albums.Count -gt 0) { Add-Result "artists" "PASS" "a search of Apple Music for artists by `"$word`" brought $($artists.Count) to the first screen within $took s, and the first opened on $counted, $($albums.Count) of them on its first screen" }
                        elseif ($words -match "^Apple Music lists no albums") { Add-Result "artists" "PASS" "a search of Apple Music for artists by `"$word`" brought $($artists.Count) to the first screen within $took s, and the first opened: Apple Music lists no albums for it" }
                        else { Add-Result "artists" "FAIL" "$($artists.Count) artists were found, the first opened, and no album came in 20 s. The list says: `"$words`"" }
                        Send-Back 1.5
                    }
                }
                # Back to songs, the kind the place was found on.
                $songs = Find-Id (Get-Xml) "kind_songs"
                if ($songs) { Send-Tap (Get-Box $songs) "LibraryActivity" 1 }
            }
        }
        # The search is taken away again, so that the place is left as it was found.
        Send-Tap (Get-Box (Find-Id (Get-Xml) "search")) "LibraryActivity" 1
        Assert-Safe "LibraryActivity"
        Sh ("input keyevent KEYCODE_MOVE_END" + (" KEYCODE_DEL" * $typed.Length)) | Out-Null
        Sh "input keyevent KEYCODE_ENTER" | Out-Null
        Set-Mine
        Start-Sleep -Milliseconds 800
        Hide-Keyboard
    }

    # 4. The playlists.
    $xml = Get-Xml
    Send-Tap (Get-Box (Find-Id $xml "place_playlists")) "LibraryActivity" 3
    $rows = @()
    for ($i = 0; $i -lt 8 -and $rows.Count -eq 0; $i++) { $rows = @(Get-Rows (Get-Xml) | Where-Object { $_.Opens -and $_.Whole -and $_.Enabled }); if ($rows.Count -eq 0) { Start-Sleep -Seconds 1 } }
    if (Wanted "playlists") {
        if ($rows.Count -gt 0) { Add-Result "playlists" "PASS" "$($rows.Count) playlists on the first screen of the list" }
        else { Add-Result "playlists" "FAIL" "no playlist came in 8 s"; throw "STOP: no playlist to open." }
    }

    # 5. A playlist with tracks enough to tell one from the next.
    for ($n = 0; $n -lt [Math]::Min(6, $rows.Count) -and -not $state.playlistOpen; $n++) {
        $row = @(Get-Rows (Get-Xml) | Where-Object { $_.Opens -and $_.Whole -and $_.Enabled })[$n]
        if (-not $row) { break }
        Send-Tap $row.Box "LibraryActivity" 3
        if ((Get-Front) -ne "BrowseActivity") { continue }
        $tracks = @()
        for ($i = 0; $i -lt 8 -and $tracks.Count -eq 0; $i++) { $tracks = @(Get-Rows (Get-Xml) | Where-Object { -not $_.Opens -and $_.Whole -and $_.Enabled }); if ($tracks.Count -eq 0) { Start-Sleep -Seconds 1 } }
        $different = @($tracks | ForEach-Object { $_.Title } | Select-Object -Unique).Count
        if ($different -ge 3) { $state.playlistOpen = $true; $state.rows = $tracks; $state.which = $n + 1 } else { Send-Back 1.5 }
    }
    if (Wanted "playlist") {
        if ($state.playlistOpen) { Add-Result "playlist" "PASS" "playlist $($state.which) of the list opened, with $($state.rows.Count) tracks on its first screen" }
        else { Add-Result "playlist" "FAIL" "none of the first playlists opened with three tracks or more"; throw "STOP: no playlist to play." }
    }
    if (-not $state.playlistOpen) { throw "STOP: no playlist to play." }

    # 6. Shuffle.
    if (Wanted "shuffle") {
        $script:changed = $true
        $since = Get-Stamp
        Send-Tap (Get-Box (Find-Id (Get-Xml) "shuffle_playlist")) "BrowseActivity" 0.5
        $choice = Wait-Choice $since "playShuffled"
        if ($choice.Answer -ne "accepted") { Add-Result "shuffle" "FAIL" "the helper's answer: $($choice.Answer)" }
        else {
            $end = Wait-Log $since "^play: request $($choice.Id), (Playing|Failed)" 60
            if (-not $end) { Add-Result "shuffle" "FAIL" "accepted, and no word in a minute that it plays" }
            elseif ($end.Text -match "Failed") { Add-Result "shuffle" "FAIL" "accepted, then: $($end.Text -replace '^play: request \d+, ', '')" }
            else {
                $word = Wait-ShuffleWord "on" 20
                # Where it began is told and not judged: a shuffled playlist can begin at its first track.
                $began = (Read-Bar).Title
                $script:played += $began
                $place = Get-Place $began $state.rows
                $where = if ($place) { "it began at track $place of the playlist" } else { "it began at a track that is not among the $($state.rows.Count) on the playlist's first screen" }
                if ($word -eq "on") { Add-Result "shuffle" "PASS" "accepted, plays, and the helper says Music's shuffle is on; $where" }
                else { Add-Result "shuffle" "FAIL" "it plays, and in 20 s the helper did not say that Music's shuffle is on; $where" }
            }
        }
    }

    # 7. A track that ends goes on to another. With Music's repeat at One it played again, as the owner heard.
    if (Wanted "goes-on") {
        $script:changed = $true
        $moves = @()
        foreach ($time in 1, 2) {
            $move = Send-ToTheEnd "BrowseActivity"
            $moves += $move
            if (-not $move.After) { break }
        }
        $came = @($moves | Where-Object { $_.After })
        $names = @($moves[0].Before) + @($came | ForEach-Object { $_.After })
        $script:played += $names
        if ($came.Count -eq 2 -and @($names | Select-Object -Unique).Count -eq 3) { Add-Result "goes-on" "PASS" "two tracks ended, and each time another track came by itself, after $($moves[0].Seconds) s and $($moves[1].Seconds) s: three different tracks in a row" }
        elseif ($came.Count -eq 2) { Add-Result "goes-on" "FAIL" "two tracks ended, and the first of the three came again as the third" }
        else { Add-Result "goes-on" "FAIL" "track $($came.Count + 1) was sent to its end, and the bar named no other track in $($moves[-1].Seconds) s: it played again, or Music stopped" }
    }

    # 8. A plain Play: the playlist's own order, and shuffle off again.
    if (Wanted "in-order") {
        $script:changed = $true
        if ((Get-Front) -ne "BrowseActivity") { throw "STOP: the playlist is not in front." }
        $rows = @(Get-Rows (Get-Xml) | Where-Object { -not $_.Opens -and $_.Enabled })
        $since = Get-Stamp
        Send-Tap (Get-Box (Find-Id (Get-Xml) "play_playlist")) "BrowseActivity" 0.5
        $choice = Wait-Choice $since "play"
        if ($choice.Answer -ne "accepted") { Add-Result "in-order" "FAIL" "the helper's answer: $($choice.Answer)" }
        else {
            $end = Wait-Log $since "^play: request $($choice.Id), (Playing|Failed)" 60
            if (-not $end -or $end.Text -match "Failed") { Add-Result "in-order" "FAIL" "accepted, then: $(if ($end) { $end.Text -replace '^play: request \d+, ', '' } else { 'no word in a minute that it plays' })" }
            else {
                # A helper that has not said how Music's shuffle stands is not failed for that.
                $word = Wait-ShuffleWord "off" 8
                Start-Sleep -Seconds 5
                $first = Read-Bar
                $move = Send-ToTheEnd "BrowseActivity"
                $script:played += @($first.Title, $move.After) | Where-Object { $_ }
                $said = @()
                $from = Get-Place $first.Title $rows
                $to = if ($move.After) { Get-Place $move.After $rows }
                $shuffleSays = if ($word) { "says Music's shuffle is $word" } else { "has not said how Music's shuffle stands" }
                if ($word -eq "on") { $said += "the helper still says that Music's shuffle is on" }
                if (-not $move.After) { $said += "the bar named no other track when the first was sent to its end" }
                if ($loose) {
                    # Music passes over a track that is not ticked and one it has no file for, and the helper's
                    # list does not mark them, as the Hi-Fi Mac found on Dec 23, 2026. So in a real library the
                    # order may skip. It must not go back.
                    if (-not $from) { $said += "it began at a track that is not on the playlist's first screen" }
                    elseif ($to -and $to -le $from) { $said += "it began at track $from and went back to track $to" }
                    if ($said.Count -gt 0) { Add-Result "in-order" "FAIL" ($said -join "; ") }
                    elseif (-not $to) { Add-Result "in-order" "SKIP" "it began at track $from and went on to a track below the first screen, so the order could not be judged; the helper $shuffleSays" }
                    else { Add-Result "in-order" "PASS" "it began at track $from and went on to track $to by itself, in the list's order$(if ($from -ne 1 -or $to -ne $from + 1) { ', passing over what Music does not play' }); the helper $shuffleSays" }
                } else {
                    if ($from -ne 1) { $said += "it began at $(if ($from) { "track $from of the playlist" } else { "a track that is not on the playlist's first screen" }) and not at its first" }
                    if ($move.After -and $to -ne 2) { $said += "after it came $(if ($to) { "track $to" } else { "a track that is not on the first screen" }) and not the second" }
                    if ($said.Count -eq 0) { Add-Result "in-order" "PASS" "it began at the first track, went on to the second by itself, and the helper $shuffleSays" }
                    else { Add-Result "in-order" "FAIL" ($said -join "; ") }
                }
            }
        }
    }

    # 9. Play next. It comes after the plain Play, when Music goes through the playlist in an order,
    # and a track above the playing one is put next: Music would not have gone on to that one by
    # itself. On Dec 23, 2026 this check passed on the phone with the last track of the screen put
    # next, which Music may have been going on to anyway.
    if (Wanted "play-next") {
        $script:changed = $true
        if ((Get-Front) -ne "BrowseActivity") { throw "STOP: the playlist is not in front." }
        $bar = Read-Bar
        $rows = @(Get-Rows (Get-Xml) | Where-Object { -not $_.Opens -and $_.Whole -and $_.Enabled -and $_.More })
        $at = Get-Place $bar.Title $rows
        $pick = $null
        $how = "a track above the playing one"
        if ($at -and $at -gt 1) {
            $above = @($rows[0..($at - 2)] | Where-Object { $_.Title -ne $bar.Title })
            # Best of all one that played earlier in the run: the helper's list does not say which tracks Music can play.
            $pick = $above | Where-Object { $script:played -contains $_.Title } | Select-Object -Last 1
            if ($pick) { $how = "a track above the playing one, which played earlier in the run" } else { $pick = $above | Select-Object -Last 1 }
        }
        if (-not $pick) {
            # The playing track is the first on the screen, or is not on it. Then a track that is not the line after it.
            $pick = $rows | Where-Object { $_.Title -ne $bar.Title -and (-not $at -or (Get-Place $_.Title $rows) -gt $at + 1) } | Select-Object -Last 1
            $how = if ($at) { "a track two lines or more below the playing one" } else { "a track of the first screen, with the playing one not on it" }
        }
        if (-not $pick) { Add-Result "play-next" "SKIP" "no track on the screen to put next that Music would not go on to anyway" }
        else {
            $place = Get-Place $pick.Title $rows
            $playing = if ($at) { "track $at" } else { "a track beyond the first screen" }
            Send-Tap $pick.More "BrowseActivity" 1.5
            $next = Find-Id (Get-Xml) "song_next"
            if (-not $next) { Add-Result "play-next" "FAIL" "the ways to play a song did not open" }
            else {
                $since = Get-Stamp
                Send-Tap (Get-Box $next) $null 0.5
                $choice = Wait-Choice $since "playNext" 30
                if ($choice.Answer -ne "accepted") { Add-Result "play-next" "FAIL" "the helper's answer: $($choice.Answer)" }
                else {
                    # The app looks for the track in Music's list by itself, three times within some seconds.
                    $look = Wait-Log $since "^up next: the track put next (is number \d+|is not there by its names|was not looked for in Music's list)$" 10
                    $words = if ($look) { $look.Text -replace "^up next: the track put next ", "" } else { "" }
                    if ($words -eq "is number 1") { Add-Result "put-first" "PASS" "Music's list had the track first, by the app's own look" }
                    elseif ($words -like "is*") { Add-Result "put-first" "FAIL" "in Music's list the track $words" }
                    else { Add-Result "put-first" "SKIP" "the helper gave no list of Music's to look in" }
                    Start-Sleep -Seconds 2
                    $move = Send-ToTheEnd "BrowseActivity"
                    $came = if ($move.After) { Get-Place $move.After $rows }
                    if (-not $move.After) { Add-Result "play-next" "FAIL" "$how, track $place, was put next while $playing played, and the helper took it. When the playing track was sent to its end the bar named no other in $($move.Seconds) s" }
                    elseif ($move.After -eq $pick.Title) { Add-Result "play-next" "PASS" "$how, track $place, was put next while $playing played. The helper took it, and it was the one that came when the playing track ended" }
                    else { Add-Result "play-next" "FAIL" "$how, track $place, was put next while $playing played, and the helper took it. When the playing track ended, $(if ($came) { "track $came" } else { "a track that is not on the first screen" }) came" }
                }
            }
        }
    }

    # 10. The transport. Next is tapped on Now Playing and judged by the bar, which names the track.
    if (Wanted "transport") {
        $script:changed = $true
        if ((Get-Front) -ne "BrowseActivity") { throw "STOP: the playlist is not in front." }
        $before = (Read-Bar).Title
        Send-OnNowPlaying "BrowseActivity" { Send-Tap (Get-TopBox "next") "NowPlayingActivity" 0.5 }
        $other = Wait-OtherTrack $before 20
        Add-Result "next" $(if ($other) { "PASS" } else { "FAIL" }) $(if ($other) { "another track came, $($other.Seconds) s after the tap" } else { "the bar named no other track in 20 s" })
        Show-NowPlaying
        if ((Read-Player) -ne "Playing") { Send-Tap (Get-TopBox "play") "NowPlayingActivity" 2; $null = Wait-Player "Playing" }
        # Pause.
        Send-Tap (Get-TopBox "play") "NowPlayingActivity" 1.5
        $now = Wait-Player "Paused"
        Add-Result "pause" $(if ($now -eq "Paused") { "PASS" } else { "FAIL" }) "after the tap, Music: $now"
        # Play.
        Send-Tap (Get-TopBox "play") "NowPlayingActivity" 1.5
        $now = Wait-Player "Playing"
        Add-Result "play" $(if ($now -eq "Playing") { "PASS" } else { "FAIL" }) "after the tap, Music: $now"
        # Back, which goes to the start of the track: after some seconds of it, the place is near nothing again.
        Start-Sleep -Seconds 12
        Set-Awake
        Send-Tap (Get-TopBox "back") "NowPlayingActivity" 2
        Send-Tap (Get-TopBox "play") "NowPlayingActivity" 2
        $now = Wait-Player "Paused"
        $elapsed = Read-Elapsed
        if ($now -ne "Paused") { Add-Result "back" "FAIL" "Music could not be paused to read the place: $now" }
        elseif ($null -eq $elapsed) { Add-Result "back" "FAIL" "Now Playing gave no place to read" }
        else { Add-Result "back" $(if ($elapsed -le 6) { "PASS" } else { "FAIL" }) "twelve seconds into a track, Back put it at $elapsed s" }
    }

    # 11. Up Next on Now Playing: the line names the first track of the list that a tap on it opens,
    # and Back puts the list away and leaves the app open. It is read with Music paused, as the
    # transport's check leaves it, since the screen gives nothing to read while a track plays.
    if (Wanted "up-next") {
        Show-NowPlaying
        $xml = Get-Xml
        $line = Find-Id $xml "up_next_top"
        if (-not $xml) { Add-Result "up-next" "SKIP" "Now Playing could not be read, as it cannot while a track plays" }
        elseif (-not $line) { Add-Result "up-next" "SKIP" $(if (Find-Log "00-00" "^up next: the helper does not have it") { "the helper does not have Up Next" } else { "Now Playing has no line for it, as with no track" }) }
        else {
            $names = ([string]$line.text) -replace "^Up Next:\s*", ""
            Send-Tap (Get-Box (Find-Id $xml "middle")) "NowPlayingActivity" 2
            $open = Get-Xml
            $rows = @(if ($open) { $open.SelectNodes("//node[@resource-id='${app}:id/up_next_list']//node[@resource-id='${app}:id/row_title']") })
            $words = [string](Find-Id $open "up_next_words").text
            if ($rows.Count -eq 0 -and -not $words) { Add-Result "up-next" "FAIL" "a tap on the line opened no list" }
            else {
                $what = if ($rows.Count -gt 0) { "the opened list has $($rows.Count) tracks in sight" } else { "the opened list has no track, and words for that" }
                # With repeat of the one track the line says so, whatever the list has.
                $right = $rows.Count -eq 0 -or $names -eq [string]$rows[0].text -or $names -eq "this track again"
                Assert-Safe "NowPlayingActivity"
                Sh "input keyevent KEYCODE_BACK" | Out-Null
                Set-Mine
                Start-Sleep -Milliseconds 1500
                $stays = (Get-Front) -eq "NowPlayingActivity"
                $after = if ($stays) { Get-Xml }
                $gone = $after -and -not (Find-Id $after "up_next_list") -and -not (Find-Id $after "up_next_words")
                if (-not $right) { Add-Result "up-next" "FAIL" "$what, and the line does not name the first" }
                elseif (-not $stays) { Add-Result "up-next" "FAIL" "$what. Back left the app" }
                elseif (-not $gone) { Add-Result "up-next" "FAIL" "$what. Back was not seen to put it away" }
                else { Add-Result "up-next" "PASS" "$what$(if ($rows.Count -gt 0) { ", the first as the line names it" }). Back put it away, and the app stayed open" }
            }
        }
    }

    # 12. What a finger has to hit, by the screens the run has read. It reads none of its own.
    if (Wanted "controls") {
        $amiss = @()
        if ($script:tooSmall.Count -gt 0) { $amiss += "less than 48 dp: $(@($script:tooSmall | Sort-Object) -join ', ')" }
        if ($script:wordless.Count -gt 0) { $amiss += "no words for a screen reader: $(@($script:wordless | Sort-Object) -join ', ')" }
        if ($script:controls.Count -eq 0) { Add-Result "controls" "SKIP" "no screen was read, or the device does not say how fine it is" }
        elseif ($amiss.Count -gt 0) { Add-Result "controls" "FAIL" ($amiss -join "; ") }
        else { Add-Result "controls" "PASS" "each of the $($script:controls.Count) kinds of control on the run's screens is at least 48 dp either way and has words" }
    }
} catch {
    $state.stopped = $_.Exception.Message
    Add-Result "run" "STOP" $state.stopped
} finally {
    # Left as a listener would want it found: Now Playing in front, and Music paused when the run played anything.
    try {
        if ($state.stopped -notmatch "somebody") {
            if (Get-Front) {
                Show-NowPlaying
                if ($script:changed) {
                    $now = Read-Player
                    if ($now -eq "Playing") { Send-Tap (Get-TopBox "play") "NowPlayingActivity" 2; $now = Wait-Player "Paused" }
                    Write-Host "      at the end: Music $now"
                } else { Write-Host "      at the end: Music is as it was found. The run played nothing." }
            }
            $word = Get-ShuffleWord
            if ($word) { Write-Host "      at the end: shuffle $word" }
            if ($SleepAfter -or -not $state.wasAwake) { Sh "input keyevent KEYCODE_SLEEP" | Out-Null }
        }
    } catch { Write-Host "      the tidying up stopped: $($_.Exception.Message)" }
    try { Sync-Log } catch { Write-Host "      the log could not be read at the end: $($_.Exception.Message)" }
    Stop-Stream
    Start-Sleep -Milliseconds 300
    $script:log | ForEach-Object { "$($_.At) $($_.Text)" } | Set-Content (Join-Path $Out "app-log.txt")
    foreach ($part in $script:streamParts) { Remove-Item $part, "$part.err" -ErrorAction SilentlyContinue }
    [pscustomobject]@{ target = $Target; began = "$began"; stopped = $state.stopped; checks = $script:results.ToArray() } | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $Out "results.json")
}
$passed = @($script:results | Where-Object { $_.Result -eq "PASS" }).Count
$failed = @($script:results | Where-Object { $_.Result -in "FAIL", "STOP" }).Count
Write-Host ("{0} of {1} checks passed. The app's log and the results are in {2}" -f $passed, $script:results.Count, $Out)
if ($failed -gt 0) { exit 1 }
