# SPDX-License-Identifier: GPL-3.0-only
#
# Goes through the app's screens on a phone or a tablet and says of each whether it came with what
# belongs on it: the connection, Now Playing, the start page, Apple Music searched for songs, for
# albums and for artists, with an album and an artist opened, the library's lists with one opened,
# the playlists with one opened, and Up Next. The songs that were found are moved, left and come
# back to, and have to be where they were left. The app is then ended while it is out of sight, as
# Android does when it wants the room, and has to have the search still when it is opened again.
# The run starts the app as Android's installer does, and its icon has to bring back the screen that
# was open, with no other over it. Settings is moved to its end, left and come back to, and has to be
# there still. Then it is left by the arrow it has on it, and on an emulator the pairing screen is
# too. On an emulator what opens a page, or opens or closes a question, is also tapped twice: the
# second tap may do nothing with what came.
#
#   screen-check.ps1 -Target emulator     an emulator, against the stand-in on this computer
#   screen-check.ps1 -Target phone        the phone on USB, against the helper it is paired with
#   screen-check.ps1 -Target tablet       the tablet on USB
#
# IT PLAYS NOTHING, AND CHANGES NOTHING at the helper's Mac. In a list it taps only a line that
# opens, in an album only the way to its artist, on Now Playing only the way to the library, the way
# to Settings and Up Next, and in Settings only the arrow that leads out of it. On an emulator it
# opens the pairing screen as well, and pairs nothing. An app that takes the second of two taps for
# one of its own would play, pause or move the music there, or put the track into a playlist, so that
# is tried on an emulator alone.
#
# It goes by the screens alone, so it runs on the app as it is released, which writes no log. The
# other check here, remote-check.ps1, plays, and needs a build made for trying the app out. On a
# device of the owner's either runs at the owner's word: it has the device for two minutes or three.
#
# No name of a track, an album, an artist or a playlist is written to the results, nor the name of
# the Mac: a name is compared where it is read and then let go.
param(
    [ValidateSet("emulator", "phone", "tablet")][string]$Target = "emulator",
    [string]$Serial = "emulator-5554",
    # Where the results are written, and with -Shots the pictures.
    [string]$Out = (Join-Path ([System.IO.Path]::GetTempPath()) "ratecue-screen-check"),
    # Which checks to run, by the names in $checks below. All of them when none is given, but for "asked", "more" and "turned", which -Turn adds.
    [string[]]$Only = @(),
    # The word Apple Music is searched for. It goes to the helper and from there to Apple's search.
    [ValidatePattern("^[a-z]{2,20}$")][string]$Search = "blue",
    # The word artists are searched for. The same word when none is given, and on an emulator a word
    # that is in a name the stand-in has.
    [ValidatePattern("^[a-z]{0,20}$")][string]$Artist = "",
    # Turns the screen by a quarter and back while a playlist is open, while an album is open that
    # then leads to its artist, and on an emulator also while the app asks how to play a song. For
    # that the device's own setting of how its screen turns is changed for some seconds, and then
    # put back as it was.
    [switch]$Turn,
    # Leaves the app as it is found, with no fresh start.
    [switch]$NoRestart,
    # Sends the device to sleep at the end, also when it was awake at the start.
    [switch]$SleepAfter,
    # Keeps a picture of each screen beside the results. They show names, so they are not for the repository.
    [switch]$Shots
)
$ErrorActionPreference = "Stop"
$checks = "connects", "now-playing", "start-page", "songs", "left-at", "ended", "asked", "albums", "more", "artists", "library", "playlists", "playlist", "turned", "up-next", "icon", "settings", "leaves", "twice", "controls", "crashes"
. (Join-Path $PSScriptRoot "device.ps1")

# What "sought" has is the word this run left in the search field, and nothing while the field is empty.
$state = [ordered]@{ wasAwake = $true; playing = $false; process = $null; ended = $false; sought = ""; turn = $null; stopped = $null; shots = 0; heard = $false; apart = $null }

# ---- what this run reads -------------------------------------------------------------------

# What stands on the screen in words, or nothing while a track moves the position. On a tablet that
# has Now Playing beside the library that is on every screen. Where the views are is known all the same.
function Read-Screen {
    if ($state.playing -and (Find-View (Get-Views) "position")) { return $null }
    Get-Xml 2
}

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

# Waits for the list on the screen to come: with lines, or with words that say why it has none.
function Wait-List([double]$seconds = 20) {
    $began = Get-Date
    while ($true) {
        $views = @(Get-Views)
        $lines = @(Get-Lines $views)
        $took = [int][Math]::Ceiling(((Get-Date) - $began).TotalSeconds)
        $last = ((Get-Date) - $began).TotalSeconds -ge $seconds
        $spoken = Find-View $views "status"
        if ($lines.Count -gt 0 -or $spoken -or $last) {
            $xml = Read-Screen
            $words = if ($spoken) { Get-Words $xml "status" }
            # While the helper is asked, the place says so. A screen that cannot be read is taken as it is once it has lines.
            $asking = $spoken -and ($words -match "^(Searching|Asking)" -or (-not $xml -and $lines.Count -eq 0))
            if ($last -or -not $asking) { return [pscustomobject]@{ Lines = $lines; Words = "$words"; Spoken = [bool]$spoken; Xml = $xml; Views = $views; Seconds = $took } }
        }
        Start-Sleep -Milliseconds 400
    }
}

# Where the list on the screen is: how far its first line in sight begins from the list's top, and that line's name where it can be read.
function Get-Spot {
    $views = @(Get-Views)
    $list = Find-View $views "list"
    $first = @(Get-Lines $views)[0]
    if (-not $list -or -not $first) { return }
    $xml = Read-Screen
    [pscustomobject]@{ From = $first.Box.T - $list.T; Name = if ($xml) { @(Get-Rows $xml)[0].Title } }
}

function Test-Spot($one, $other) { $one -and $other -and [Math]::Abs($one.From - $other.From) -le 2 -and (-not $one.Name -or -not $other.Name -or $one.Name -eq $other.Name) }

# How far down Settings is, by where its last button stands. Nothing while that is not in sight.
function Get-End { (Get-Box (Find-Id (Get-Xml) "forget")).T }

# Moves Settings to its end. Gives back where its last button came to rest, and how many moves that took: one, where it was all in sight.
function Move-SettingsToEnd {
    $end = Get-End
    $moves = 0
    do {
        $before = $end
        Assert-Safe "SettingsActivity"
        Send-SwipeUp
        Set-Mine
        Start-Sleep -Milliseconds 900
        $end = Get-End
    } while (++$moves -lt 10 -and (-not $end -or $end -ne $before))
    [pscustomobject]@{ End = $end; Moves = $moves }
}

# Taps the arrow that leads out of the screen in front, and says whether it led to this other one.
function Test-Leaves([string]$from, [string]$to) {
    $arrow = Find-View (Get-Views) "leave"
    if (-not $arrow) { return $false }
    Send-Tap $arrow $from 1.5
    (Get-Front) -eq $to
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

# Waits for lines in the list on the screen, with no word over them such as that a search is on its way. It reads no words, and so is quick.
function Wait-Lines([double]$seconds = 25) {
    $until = (Get-Date).AddSeconds($seconds)
    while ((Get-Date) -lt $until) {
        $views = @(Get-Views)
        if (@(Get-Lines $views).Count -gt 0 -and -not (Find-View $views "status")) { return }
        Start-Sleep -Milliseconds 300
    }
}

# Opens one of the first lines that open, and gives back the page that came: its list, and whether it is named as the line was.
function Open-One($list, [string]$page) {
    $lines = if ($list.Xml) { @(Get-Rows $list.Xml | Where-Object { $_.Opens -and $_.Whole -and $_.Enabled }) } else { @($list.Lines | Where-Object { $_.Opens -and $_.Whole }) }
    foreach ($line in @($lines | Select-Object -First 3)) {
        Send-Tap $line.Box "any" 0.6
        $there = $null
        for ($i = 0; $i -lt 10 -and -not $there; $i++) { $there = Find-View (Get-Views) $page; if (-not $there) { Start-Sleep -Milliseconds 300 } }
        if (-not $there) { continue }
        $came = Wait-List 20
        $name = Get-Words $came.Xml $page
        return [pscustomobject]@{ List = $came; Name = $name; Other = $line.Title -and $name -and $line.Title.Trim() -ne $name.Trim() }
    }
}

# The page is put away by the device's own Back, and the library's lists are there again.
function Close-Page {
    Send-Back 0.8
    for ($i = 0; $i -lt 6; $i++) { if (Find-View (Get-Views) "places") { return $true }; Start-Sleep -Milliseconds 400 }
    $false
}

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

# The search as the library has it in front: its list, the word in the field, and the kind that is chosen. The last two are nothing where they cannot be read.
function Read-Search([double]$seconds = 20) {
    for ($i = 0; $i -lt 8 -and -not (Find-View (Get-Views) "places"); $i++) { Start-Sleep -Milliseconds 400 }
    $list = Wait-List $seconds
    $kind = foreach ($one in "kind_songs", "kind_albums", "kind_artists") { $node = Find-Id $list.Xml $one; if ($node -and $node.checked -eq "true") { $one } }
    [pscustomobject]@{ List = $list; Word = "$(Get-Words $list.Xml 'search')".Trim(); Kind = "$kind" }
}

# Taps one place twice, as somebody does to whom nothing seemed to happen, and waits for what comes of it.
function Send-Twice($box) {
    if (-not $box) { throw "Nothing to tap: the control was not on the screen." }
    Assert-Safe "any"
    Sh "(input tap $($box.X) $($box.Y) & sleep 0.45; input tap $($box.X) $($box.Y); wait)" | Out-Null
    $state.apart = Get-Apart
    Set-Mine
    Start-Sleep -Milliseconds 2500
}

# How long after the first of two taps the second came, in milliseconds, by Android's own list of the last touches. Each of the two is a program
# of its own, and a busy device starts one of them late. Nothing where Android does not say.
function Get-Apart {
    $ages = @(Sh "dumpsys input | grep -A14 RecentQueue" | ForEach-Object { if ($_ -match "MotionEvent.*\bage=([\d.]+)ms") { [double]$Matches[1] } })
    if ($ages.Count -ge 4) { [int]($ages[-3] - $ages[-2]) }
}

# What Now Playing says of Music, to be compared and then let go: whether the button is Play or Pause, the track, and how far
# it is. Nothing while Music plays, since Android gives no words of a screen on which something moves.
function Read-Music {
    Show-NowPlaying
    $xml = Get-Xml 2
    if (Find-Id $xml "play") { "{0}|{1}|{2}" -f (Find-Id $xml "play").'content-desc', (Get-Words $xml "title"), (Get-Words $xml "elapsed") }
}

# True where Music plays in both of these, or in neither.
function Test-Same([string]$one, [string]$other) { $one -and $other -and $one.Split("|")[0] -eq $other.Split("|")[0] }

function Save-Shot([string]$name) {
    if (-not $Shots) { return }
    $state.shots++
    Sh "screencap -p /sdcard/rcr-check.png" | Out-Null
    & $adb @sel pull /sdcard/rcr-check.png (Join-Path $Out ("{0:00}-{1}.png" -f $state.shots, $name)) 2>&1 | Out-Null
    Sh "rm -f /sdcard/rcr-check.png" | Out-Null
}

# How many there are of something, in words.
function Get-Count([int]$count, [string]$of) { "$count $of$(if ($count -ne 1) { 's' })" }

# What the place says of its list, for a result. The app's own words have no names in them.
function Get-Said($list) { if ($list.Words) { ", and the place says: `"$($list.Words)`"" } }

# What a check says of a page that was opened, and whether there is something amiss with it.
function Test-Page([string]$check, [string]$what, $page, [bool]$closed) {
    if (-not $page) { Add-Result $check "FAIL" "$what, and none of the first opened"; return }
    if ($page.List.Words -match "is older than this app") { Add-Result $check "SKIP" "$what, and the helper is one built before it had the one that was opened, as the app says"; return }
    $count = $page.List.Lines.Count
    $said = if ($page.List.Words) { ". It says: `"$($page.List.Words)`"" } else { "" }
    $why = @()
    # An artist can be one that Apple Music lists no albums of, and is then opened all the same.
    if ($count -eq 0 -and $page.List.Words -notmatch "^Apple Music lists no albums") { $why += "it had no lines in 20 s" }
    if ($page.Other) { $why += "it has another name than the line that was tapped" }
    if (-not $closed) { $why += "Back did not lead to the library's lists" }
    if ($why.Count -gt 0) { Add-Result $check "FAIL" "$what, and one was opened: $($why -join ', and ')$said" }
    else { Add-Result $check "PASS" "$what, and one was opened$(if ($page.Name) { ' under its name' }), with $(Get-Count $count 'line') on its first screen$said" }
}

# ---- how the device is held ----------------------------------------------------------------

# Whether the screen is wider than it is high.
function Test-Wide { $size = Get-Size; $size.Wide -gt $size.High }

function Set-Wide([bool]$wide) {
    if (-not $state.turn) {
        $was = @{ accelerometer_rotation = "$(Sh 'settings get system accelerometer_rotation')".Trim(); user_rotation = "$(Sh 'settings get system user_rotation')".Trim() }
        # What is not known cannot be put back, and is then not changed.
        if ($was.Values -contains "") { Assert-There; throw "The device did not say how its screen turns." }
        $state.turn = $was
    }
    Sh "settings put system accelerometer_rotation 0" | Out-Null
    foreach ($to in 1, 0) {
        Sh "settings put system user_rotation $to" | Out-Null
        for ($i = 0; $i -lt 8; $i++) { Start-Sleep -Milliseconds 400; if ((Test-Wide) -eq $wide) { Start-Sleep -Milliseconds 800; return $true } }
    }
    $false
}

# Puts the device's setting back and reads it again. A USB link that dropped meanwhile is waited for.
function Restore-Turn {
    if (-not $state.turn) { return }
    for ($i = 0; $i -lt 40; $i++) {
        $left = 0
        foreach ($name in "user_rotation", "accelerometer_rotation") {
            $was = $state.turn[$name]
            if ($was -match "^\d+$") { Sh "settings put system $name $was" | Out-Null } else { Sh "settings delete system $name" | Out-Null }
            if ("$(Sh "settings get system $name")".Trim() -ne $was) { $left++ }
        }
        if ($left -eq 0) { $state.turn = $null; return }
        Start-Sleep -Seconds 1
    }
    throw "the device did not take it in 40 s. Before the run accelerometer_rotation was $($state.turn['accelerometer_rotation']) and user_rotation $($state.turn['user_rotation'])."
}

# The page that is open, after the screen was turned: its name where it can be read, how many lines it has, and whether Now Playing is beside it.
function Read-Page {
    $list = Wait-List 10
    $page = Find-View $list.Views "part_title"
    [pscustomobject]@{
        Open = [bool]$page
        Name = Get-Words $list.Xml "part_title"
        Lines = $list.Lines.Count
        Beside = [bool]((Find-View $list.Views "tablet_library") -and (Find-View $list.Views "tablet_playing"))
    }
}

# ---- the run -------------------------------------------------------------------------------

# The number of the app's process, or nothing while it has none. An older Android lists all of them for "ps", and a newer one for "ps -A".
# Android's "pidof" is not asked: that of Android 6 lists every process there is, whatever name it is given.
function Get-AppProcess {
    foreach ($line in @(Sh "(ps; ps -A) 2>/dev/null | grep $app")) { if ($line -match "^\S+\s+(\d+)\s.*\s$([regex]::Escape($app))\s*$") { return $Matches[1] } }
}

# How many of the app's own lines an Android log has since the run began. Android writes down there that an app ended by a fault or hung, for a released app too.
function Measure-Log([string]$log, [string]$line) {
    @(Sh "logcat -b $log -d -v time" | Where-Object { $_ -match "^(\d\d-\d\d \d\d:\d\d:\d\d\.\d+)" -and $Matches[1] -ge $began -and $_ -match $line -and $_ -match [regex]::Escape($app) }).Count
}

$turns = if ($Only.Count -gt 0) { $Only -contains "turned" } else { [bool]$Turn }
$asks = if ($Only.Count -gt 0) { $Only -contains "asked" } else { $Turn -and -not $real }
$leads = if ($Only.Count -gt 0) { $Only -contains "more" } else { [bool]$Turn }
$twice = if ($Only.Count -gt 0) { $Only -contains "twice" } else { -not $real }
$started = Get-Date
try {
    Assert-There
    $state.wasAwake = Test-Open
    if (-not $state.wasAwake) { Wake | Out-Null }
    if ($real -and (Test-Finger)) { throw "STOP: somebody is using the device. Nothing was tapped." }
    if (-not $NoRestart) {
        Sh "am force-stop $app" | Out-Null
        Start-Sleep -Milliseconds 500
    }
    $began = Get-Stamp
    $asked = Get-Date
    if (-not (Get-Front)) { Start-App -AsInstaller:(-not $NoRestart) }
    for ($i = 0; $i -lt 10; $i++) { $views = @(Get-Views); if ((Find-View $views "playing") -or (Find-View $views "unpaired") -or @(Get-Stack).Count -gt 1) { break }; Start-Sleep -Milliseconds 400 }
    $state.process = Get-AppProcess
    Show-NowPlaying
    $views = @(Get-Views)
    if (Find-View $views "unpaired") { throw "STOP: the app is not paired with a helper." }
    $size = Get-Size
    $kind = if (-not (Find-View $views "tablet_playing")) { "a phone's screens" } elseif (-not (Find-View $views "tablet_library")) { "a tablet's window, with the library and Now Playing one at a time" } else { "a tablet's window, with the library and Now Playing together" }
    Write-Host ("      {0} by {1} dp: the app shows {2}" -f [int]($size.Wide / (Get-Density)), [int]($size.High / (Get-Density)), $kind)

    # 1. The connection, by Settings, which also says what plays. The first line it says that in ends the reading.
    do { $said = Read-Settings 5 "Music" } while ($said["link"] -notmatch "^Connected to" -and ((Get-Date) - $asked).TotalSeconds -lt 25)
    $state.playing = $said["Music"] -eq "Playing"
    $detail = "app $($said["App's version"]) of $($said["App's commit"]), helper $($said["Helper's version"]) of $($said["Helper's commit"]); Music: $($said["Music"])"
    if ($said["link"] -match "^Connected to") { if (Wanted "connects") { Add-Result "connects" "PASS" "$(if (-not $NoRestart) { 'after a fresh start ' })Settings says connected; $detail" } }
    else { Add-Result "connects" "FAIL" "Settings did not say connected in 25 s; $detail"; throw "STOP: no connection to the helper." }

    # 2. Now Playing.
    if (Wanted "now-playing") {
        $views = @(Get-Views)
        $xml = Read-Screen
        Save-Shot "now-playing"
        $missing = @("artwork", "position", "back", "play", "next" | Where-Object { -not (Find-View $views $_ $(if (Find-View $views "tablet_playing") { "tablet_playing" } else { "" })) })
        if (Find-View $views "title") {
            $artwork = Find-Id $xml "artwork"
            $picture = if (-not $artwork) { "its picture's place" } elseif ($artwork.'content-desc' -match "^No picture came") { "the mark for a track with no picture" } else { "its picture" }
            if ($missing.Count -gt 0) { Add-Result "now-playing" "FAIL" "a track is there, and not in sight: $($missing -join ', ')" }
            else { Add-Result "now-playing" "PASS" "a track is there, with $picture, its position and the transport" }
        }
        elseif (Find-View $views "nothing") { Add-Result "now-playing" "PASS" "no track is there, and the screen says why" }
        else { Add-Result "now-playing" "FAIL" "there is no track, and no word of why" }
    }

    # 3. Apple Music before anything is searched for: Home, or how to search, and the listener's playlists under either.
    if (Wanted "start-page") {
        Open-Place "place_apple_music"
        $list = Wait-List 26
        Save-Shot "start-page"
        $titles = @($list.Views | Where-Object { $_.Id -eq "section_title" -and $_.Shown }).Count
        $has = "$(Get-Count $titles 'title') and $(Get-Count $list.Lines.Count 'line') on its first screen"
        if (-not $list.Spoken -and $titles -gt 0 -and $list.Lines.Count -gt 0) { Add-Result "start-page" "PASS" "Home came within $($list.Seconds) s, with $has" }
        elseif ($list.Words -match "^Search Apple Music") { Add-Result "start-page" "PASS" "the page says how to search, and has $has" }
        elseif ($list.Spoken -and -not $list.Xml -and $list.Lines.Count -gt 0) { Add-Result "start-page" "SKIP" "the page has words that could not be read while a track plays, and $has" }
        else { Add-Result "start-page" "FAIL" "the page has $has$(Get-Said $list)" }
    }

    # 4. Apple Music searched, which is what the app is for most of all.
    $finds = (Wanted "songs") -or (Wanted "left-at") -or (Wanted "ended") -or $asks -or (Wanted "albums") -or $leads
    if ($finds -or (Wanted "artists")) {
        Open-Place "place_apple_music"
        Send-Tap (Get-TopBox "kind_songs") "any" 0.4
        if ($finds) {
            Search-For $Search
            $list = Wait-List 25
            Save-Shot "songs"
            if (Wanted "songs") {
                $songs = @($list.Lines | Where-Object { -not $_.Opens }).Count
                if ($songs -gt 0) { Add-Result "songs" "PASS" "a search for `"$Search`" brought $(Get-Count $songs 'song') to the first screen within $($list.Seconds + 1) s" }
                else { Add-Result "songs" "FAIL" "a search for `"$Search`" brought no song in 25 s$(Get-Said $list)" }
            }
            # The songs are moved. They are to be there still after a look at the library, and on a phone after one at Now Playing.
            if (Wanted "left-at") {
                $top = Get-Spot
                Move-List
                $left = Get-Spot
                if (-not $top -or -not $left) { Add-Result "left-at" "SKIP" "there are no songs to move" }
                elseif (Test-Spot $top $left) { Add-Result "left-at" "SKIP" "the songs are all in sight, so there was nothing to move" }
                else {
                    $lost = @()
                    Open-Place "place_library"
                    Wait-Lines
                    Open-Place "place_apple_music"
                    Wait-Lines
                    if (-not (Test-Spot $left (Get-Spot))) { $lost += "a look at the library" }
                    $after = "a look at the library"
                    $views = Get-Views
                    if (-not ((Find-View $views "tablet_library") -and (Find-View $views "tablet_playing"))) {
                        $after += " and after one at Now Playing"
                        if ($lost.Count -gt 0) { Move-List; $left = Get-Spot }
                        Show-NowPlaying
                        Open-Library
                        Wait-Lines
                        if (-not (Test-Spot $left (Get-Spot))) { $lost += "a look at Now Playing" }
                    }
                    if ($lost.Count -gt 0) { Add-Result "left-at" "FAIL" "the songs were moved, and were not where they were left after $($lost -join ', nor after ')" }
                    else { Add-Result "left-at" "PASS" "the songs were moved, and were where they were left after $after" }
                }
            }
            # Android ends an app that is out of sight when it wants the room for another. Whoever comes back is to find the search as it was left.
            if (Wanted "ended") {
                $same = (Get-AppProcess) -eq $state.process
                Assert-Safe "any"
                Sh "input keyevent KEYCODE_HOME" | Out-Null
                Set-Mine
                # It can be ended this way only once it is out of sight, which takes it a moment. Android 7.0 does it only where the user is named.
                for ($i = 0; $i -lt 8 -and (Get-AppProcess); $i++) { Start-Sleep -Milliseconds 500; Sh "am kill --user current $app" | Out-Null; Start-Sleep -Milliseconds 300 }
                $kept = Get-AppProcess
                Assert-Safe $null
                Start-App
                for ($i = 0; $i -lt 10 -and -not (Find-View (Get-Views) "places"); $i++) { Start-Sleep -Milliseconds 400 }
                if ($kept) { Add-Result "ended" "SKIP" "the device did not end the app while it was out of sight, so there was nothing to come back from" }
                else {
                    if ($same) { $state.process = Get-AppProcess }
                    $state.ended = $true
                    Open-Library
                    Wait-Lines
                    $seen = Read-Search 1
                    Save-Shot "ended"
                    # The start page has titles over its lines, and a search has none.
                    $songs = if (@($seen.List.Views | Where-Object { $_.Id -eq "section_title" -and $_.Shown }).Count -eq 0) { @($seen.List.Lines | Where-Object { -not $_.Opens }).Count } else { 0 }
                    $read = [bool]$seen.List.Xml
                    if ($songs -gt 0 -and (-not $read -or ($seen.Word -eq $Search -and $seen.Kind -eq "kind_songs"))) { Add-Result "ended" "PASS" "the app was ended while it was out of sight, and opened again it had $(if ($read) { 'the word, and ' })$(Get-Count $songs 'song') found for it" }
                    else { Add-Result "ended" "FAIL" "the app was ended while it was out of sight, and opened again it did not have the search for songs any longer$(Get-Said $seen.List)" }
                }
            }
            # What the app asks over its screen is asked still when the device was turned. A tap beside the mark at a song's end would play the song, so this is for an emulator alone.
            if ($asks) {
                if ($real) { Add-Result "asked" "SKIP" "it is tried on an emulator only, since a tap beside the mark at a song's end plays the song" }
                else {
                    $views = @(Get-Views)
                    $list = Find-View $views "list"
                    # The mark of a line that is whole in sight. That of one the list's edge cuts can be under what is over the list.
                    Send-Tap ($views | Where-Object { $_.Id -eq "row_more" -and $_.Shown -and $_.T -ge $list.T -and $_.B -le $list.B } | Select-Object -First 1) "any" 0.8
                    $wide = Test-Wide
                    if (-not (Test-Asked)) { Add-Result "asked" "FAIL" "the mark at a song's end did not bring the ways to play it" }
                    elseif (-not (Set-Wide (-not $wide))) { Add-Result "asked" "SKIP" "the device did not turn its screen" }
                    else {
                        $turned = Test-Asked
                        $back = (Set-Wide $wide) -and (Test-Asked)
                        if ($turned -and $back) { Add-Result "asked" "PASS" "how to play a song was asked, and was asked still with the device turned and turned back" }
                        else { Add-Result "asked" "FAIL" "how to play a song was asked, and not any longer with the device turned$(if ($turned) { ' back' })" }
                    }
                    if (Test-Asked) { Sh "input keyevent KEYCODE_BACK" | Out-Null; Start-Sleep -Milliseconds 600 }
                    Restore-Turn
                    Start-Sleep -Seconds 1
                }
            }
            if (Wanted "albums") {
                Send-Tap (Get-TopBox "kind_albums") "any" 0.4
                $list = Wait-List 25
                Save-Shot "albums"
                $albums = @($list.Lines | Where-Object { $_.Opens }).Count
                if ($albums -eq 0) { Add-Result "albums" "FAIL" "a search for `"$Search`" brought no album in 25 s$(Get-Said $list)" }
                else {
                    $page = Open-One $list "album_title"
                    Save-Shot "album"
                    Test-Page "albums" "a search for `"$Search`" brought $(Get-Count $albums 'album') to the first screen" $page $(if ($page) { Close-Page } else { $true })
                }
            }
            # "More by this artist" leads from an album to its artist, also where the device was turned while the album was open.
            if ($leads) {
                Send-Tap (Get-TopBox "kind_albums") "any" 0.4
                $page = Open-One (Wait-List 25) "album_title"
                $by = if ($page) { "$(Get-Words $page.List.Xml 'album_artist')".Trim() }
                $wide = Test-Wide
                if (-not $page) { Add-Result "more" "FAIL" "a search for `"$Search`" brought no album that opened" }
                elseif (-not $by) { Add-Result "more" "SKIP" "the album that was opened names no artist that can be read" }
                elseif (-not (Set-Wide (-not $wide))) { Add-Result "more" "SKIP" "the device did not turn its screen" }
                else {
                    $xml = Read-Screen
                    $way = Get-Box (Find-Id $xml "more")
                    if (-not $xml) { Add-Result "more" "SKIP" "with the device turned a track plays beside the album, and Android gives no words of such a screen" }
                    elseif (-not $way) { Add-Result "more" "SKIP" "with the device turned, the way to more by the artist is not in sight" }
                    else {
                        Send-Tap $way "any" 1
                        # The field has the artist's name now, which is not kept.
                        $state.sought = "?"
                        $page = $null
                        $seen = Read-Search
                        Save-Shot "more"
                        $back = if (Set-Wide $wide) { Read-Search }
                        # A helper that finds no artists is asked for the albums that have the name.
                        $led, $stays = $seen, $back | ForEach-Object { [bool]($_ -and $_.Word -eq $by -and $_.Kind -in "kind_artists", "kind_albums") }
                        if ($led -and $stays) { Add-Result "more" "PASS" "an album was open, the device was turned, and `"More by this artist`" led to the album's artist, who was there still with the device turned back" }
                        elseif ($led) { Add-Result "more" "FAIL" "`"More by this artist`" led to the album's artist, who was not there any longer with the device turned back" }
                        else { Add-Result "more" "FAIL" "an album was open, the device was turned, and `"More by this artist`" did not lead to the album's artist$(Get-Said $seen.List)" }
                    }
                }
                Restore-Turn
                Start-Sleep -Seconds 1
                if ($page) { Close-Page | Out-Null }
            }
        }
        if (Wanted "artists") {
            $word = if ($Artist) { $Artist } elseif ($real) { $Search } else { "miles" }
            Send-Tap (Get-TopBox "kind_artists") "any" 0.4
            if ($state.sought -ne $word) { Search-For $word }
            $list = Wait-List 25
            Save-Shot "artists"
            $artists = @($list.Lines | Where-Object { $_.Opens }).Count
            if ($artists -gt 0) {
                $page = Open-One $list "part_title"
                Save-Shot "artist"
                Test-Page "artists" "a search for `"$word`" brought $(Get-Count $artists 'artist') to the first screen" $page $(if ($page) { Close-Page } else { $true })
            }
            elseif ($list.Words -match "does not find artists yet") { Add-Result "artists" "SKIP" "the helper is one built before it found artists, and the app says so" }
            elseif ($list.Words -match "^No artists were found") { Add-Result "artists" "SKIP" "Apple Music has no artist for `"$word`", so there was none to open" }
            else { Add-Result "artists" "FAIL" "a search for `"$word`" brought no artist in 25 s$(Get-Said $list)" }
        }
        # The place is left as a fresh start has it.
        Clear-Search
        Send-Tap (Get-TopBox "kind_songs") "any" 0.4
    }

    # 5. The library's own lists, and the first of them.
    if (Wanted "library") {
        Open-Place "place_library"
        $list = Wait-List 6
        Save-Shot "library"
        $lists = @($list.Lines | Where-Object { $_.Opens }).Count
        if ($lists -eq 0) { Add-Result "library" "FAIL" "the library shows none of its lists$(Get-Said $list)" }
        else {
            $page = Open-One $list "part_title"
            Save-Shot "library-list"
            $letters = $page -and (Find-View $page.List.Views "letters")
            Test-Page "library" "the library shows $(Get-Count $lists 'list')" $page $(if ($page) { Close-Page } else { $true })
            if ($letters) { Write-Host "      that list has letters at its edge" }
        }
    }

    # 6. The playlists, and one of them, with the screen turned while it is open where that was asked for.
    if ((Wanted "playlists") -or (Wanted "playlist") -or $turns) {
        Open-Place "place_playlists"
        $list = Wait-List 20
        Save-Shot "playlists"
        $playlists = @($list.Lines | Where-Object { $_.Opens }).Count
        if (Wanted "playlists") {
            if ($playlists -gt 0) { Add-Result "playlists" "PASS" "$(Get-Count $playlists 'playlist') on the first screen of the list" }
            else { Add-Result "playlists" "FAIL" "no playlist came in 20 s$(Get-Said $list)" }
        }
        if ($playlists -gt 0 -and ((Wanted "playlist") -or $turns)) {
            $page = Open-One $list "part_title"
            Save-Shot "playlist"
            $buttons = $page -and (Find-View $page.List.Views "play_playlist") -and (Find-View $page.List.Views "shuffle_playlist")
            if ($page -and $turns) {
                $wide = Test-Wide
                $way = if ($wide) { "upright" } else { "on its side" }
                if (-not (Set-Wide (-not $wide))) { Add-Result "turned" "SKIP" "the device did not turn its screen $way" }
                else {
                    $turned = Read-Page
                    Save-Shot "turned"
                    $back = if (Set-Wide $wide) { Read-Page }
                    $other = @($turned, $back | Where-Object { $_ -and $_.Name -and $page.Name -and $_.Name -ne $page.Name }).Count -gt 0
                    $first = "$way, the playlist $(if ($turned.Open) { "was open still, with $(Get-Count $turned.Lines 'line')$(if ($turned.Beside) { ' and Now Playing beside it' })" } else { 'was not open any longer' })"
                    $then = if (-not $back) { "and the device did not turn it back" } elseif ($back.Open) { "and turned back it was open too, with $(Get-Count $back.Lines 'line')$(if ($back.Beside) { ' and Now Playing beside it' })" } else { "and turned back it was not open" }
                    $good = $turned.Open -and $turned.Lines -gt 0 -and $back -and $back.Open -and $back.Lines -gt 0 -and -not $other
                    Add-Result "turned" $(if ($good) { "PASS" } else { "FAIL" }) "$first, $then$(if ($other) { ', and its name was another' })"
                }
                Restore-Turn
                Start-Sleep -Seconds 1
            }
            $closed = if ($page) { Close-Page } else { $true }
            if (Wanted "playlist") {
                if ($page -and -not $buttons) { Add-Result "playlist" "FAIL" "a playlist opened with no way to play it whole or shuffled" }
                else { Test-Page "playlist" "the list has playlists to open" $page $closed }
            }
        }
        Send-Tap (Get-TopBox "place_apple_music") "any" 0.4
    }

    # 7. Up Next: the line names the first track of the list that a tap on it opens, and Back puts the list away and leaves the app open.
    if (Wanted "up-next") {
        Show-NowPlaying
        $views = @(Get-Views)
        $line = Find-View $views "up_next_top"
        if (-not $line) { $line = Find-View $views "up_next_under" }
        if (-not $line) { Add-Result "up-next" "SKIP" "Now Playing has no line for it, as with no track or with a helper that does not have it" }
        else {
            $names = "$(Get-Words (Read-Screen) $line.Id)" -replace "^Up Next:\s*", ""
            Send-Tap $line "NowPlayingActivity" 1.2
            $xml = Read-Screen
            $views = @(Get-Views)
            Save-Shot "up-next"
            $rows = 0
            foreach ($view in $views) { if ($view.Id -eq "row_title" -and $view.Shown) { for ($in = $view.In; $in; $in = $in.In) { if ($in.Id -eq "up_next_list") { $rows++; break } } } }
            $instead = Find-View $views "up_next_instead"
            if (-not (Find-View $views "up_next")) { Add-Result "up-next" "FAIL" "a tap on the line opened no list" }
            elseif ($rows -eq 0 -and -not $instead) { Add-Result "up-next" "FAIL" "the opened list is empty, with no word of why" }
            else {
                $what = if ($rows -gt 0) { "the opened list has $(Get-Count $rows 'track') in sight" } else { "the opened list has no track, and words for that" }
                $first = if ($xml) { $xml.SelectSingleNode("//node[@resource-id='${app}:id/up_next_list']//node[@resource-id='${app}:id/row_title']") }
                # With repeat of the one track the line says so, whatever the list has.
                $wrong = $first -and $names -and $names -ne [string]$first.text -and $names -ne "this track again"
                Send-Back 1
                $stays = Get-Front
                $gone = $stays -and -not (Find-View (Get-Views) "up_next")
                if ($wrong) { Add-Result "up-next" "FAIL" "$what, and the line does not name the first" }
                elseif (-not $stays) { Add-Result "up-next" "FAIL" "$what. Back left the app" }
                elseif (-not $gone) { Add-Result "up-next" "FAIL" "$what. Back did not put it away" }
                else { Add-Result "up-next" "PASS" "$what$(if ($first -and $names) { ', the first as the line names it' }). Back put it away, and the app stayed open" }
            }
        }
    }

    # 8. The app's icon, where the app was first opened as Android's installer opens one. Up to App 0.4.2 each tap on it put
    # another Now Playing over what was open.
    if (Wanted "icon") {
        if ($NoRestart) { Add-Result "icon" "SKIP" "the app was left as it was found, and how it was opened is not known" }
        else {
            Open-Settings
            $before = @(Get-Stack).Count
            Assert-Safe "SettingsActivity"
            Sh "input keyevent KEYCODE_HOME" | Out-Null
            Set-Mine
            Start-Sleep -Seconds 1
            Assert-Safe $null
            Start-App
            Start-Sleep -Seconds 1
            $front = Get-Front
            $now = @(Get-Stack).Count
            if ($front -eq "SettingsActivity" -and $now -eq $before) { Add-Result "icon" "PASS" "the app was opened as Android's installer opens one, and its icon then brought back the screen that was open, with no other over it" }
            else { Add-Result "icon" "FAIL" "the app was opened as Android's installer opens one. Its icon then had $front in front in place of Settings, and $(Get-Count $now 'screen') open where there were $before" }
        }
    }

    # 9. Settings, moved to its end. Out of sight the app lets the connection go, and makes the lines anew when it is back.
    if (Wanted "settings") {
        Open-Settings
        $came = Move-SettingsToEnd
        $end = $came.End
        Save-Shot "settings"
        if (-not $end) { Add-Result "settings" "FAIL" "Settings has no end that ten moves come to" }
        elseif ($came.Moves -eq 1) { Add-Result "settings" "SKIP" "Settings is all in sight, so there was nothing to move" }
        else {
            Assert-Safe "SettingsActivity"
            Sh "input keyevent KEYCODE_HOME" | Out-Null
            Set-Mine
            Start-Sleep -Seconds 3
            Assert-Safe $null
            Start-App
            Start-Sleep -Seconds 4
            $now = if ((Get-Front) -eq "SettingsActivity") { Get-End }
            Save-Shot "settings-again"
            if ($now -and [Math]::Abs($now - $end) -le 2) { Add-Result "settings" "PASS" "Settings was moved to its end, and was there still after the app had been out of sight" }
            else { Add-Result "settings" "FAIL" "Settings was moved to its end, and was not there any longer after the app had been out of sight" }
        }
    }

    # 10. The arrow that leads out of Settings, and that of the pairing screen. A device that is set to swipes shows no Back of its own.
    # The way to the pairing screen is beside "Forget this helper", so on a device of the owner's it is not tapped.
    if (Wanted "leaves") {
        Open-Settings
        $amiss = $null
        if (-not $real) {
            Move-SettingsToEnd | Out-Null
            # Its place is read from the screen: the listing of the views does not know how far a page has been moved.
            Send-Tap (Get-Box (Find-Id (Get-Xml) "pair")) "SettingsActivity" 1.5
            if ((Get-Front) -ne "PairActivity") { $amiss = "the pairing screen did not open from Settings" }
            else {
                # Read for what a finger has to hit. No picture of it is kept: it lists the helpers on the network.
                Get-Xml | Out-Null
                if (-not (Test-Leaves "PairActivity" "SettingsActivity")) { $amiss = "no arrow on the pairing screen led back to Settings" }
            }
        }
        if (-not $amiss -and -not (Test-Leaves "SettingsActivity" "NowPlayingActivity")) { $amiss = "no arrow in Settings led back to Now Playing" }
        if ($amiss) { Add-Result "leaves" "FAIL" $amiss }
        else { Add-Result "leaves" "PASS" "$(if (-not $real) { 'the arrow on the pairing screen led back to Settings, and ' })the arrow in Settings led back to Now Playing" }
    }

    # 11. Two taps on what opens a page, or opens or closes a question. What came has something else at that place: Play, a song, the track's
    # position, a playlist. The second tap may do nothing to it. One that is taken plays, pauses or moves the music, or changes the library, so this
    # is for an emulator alone.
    if ($twice) {
        $was = if (-not $real) { Read-Music }
        if ($real) { Add-Result "twice" "SKIP" "it is tried on an emulator only, since a second tap that is taken plays or pauses the music" }
        elseif (-not $was) { Add-Result "twice" "SKIP" "Music plays, and what a second tap does to it cannot be read then" }
        else {
            $ways = [ordered]@{
                "the bar at the library's foot" = {
                    Open-Library
                    $views = @(Get-Views)
                    # Beside Now Playing it leads nowhere.
                    if ((Find-View $views "bar") -and -not (Find-View $views "tablet_playing")) { Send-Twice (Find-View $views "bar"); "tried" }
                }
                "an album" = {
                    Open-Place "place_apple_music"
                    Wait-Lines
                    # The line nearest to the middle of the screen. There the page that comes has its songs, and further up no more than its picture.
                    $middle = (Get-Size).High / 2
                    $line = Get-Lines (Get-Views) | Where-Object { $_.Opens -and $_.Whole } | Sort-Object { [Math]::Abs($_.Box.Y - $middle) } | Select-Object -First 1
                    if ($line) { Send-Twice $line.Box; "tried" }
                }
                "Cancel over a list of songs" = {
                    Open-Place "place_playlists"
                    $page = Open-One (Wait-List 20) "part_title"
                    $mark = $page.List.Views | Where-Object { $_.Id -eq "row_more" -and $_.Shown } | Select-Object -First 1
                    if ($mark) {
                        Send-Tap $mark "any" 1.2
                        $xml = Get-Xml
                        if ($xml) { Send-Twice (Get-Box $xml.SelectSingleNode("//node[@package='$app' and @resource-id='android:id/button2']")); "tried" }
                    }
                }
                "the way to the lyrics" = {
                    $way = Find-View (Get-Views) "lyrics"
                    # Where the question comes first whether they may be looked up, the second tap may not answer it either.
                    if ($way) { Send-Twice $way; if ((Get-Front) -eq "LyricsActivity") { "tried" } else { "closed" } }
                }
                "the way to add the track to a playlist" = {
                    # It is behind a tap on the picture, and the playlists come over it.
                    $picture = Find-View (Get-Views) "artwork"
                    if ($picture) { Send-Tap $picture "NowPlayingActivity" 1.5 }
                    $way = Find-View (Get-Views) "add"
                    if ($way) {
                        Send-Twice $way
                        $xml = Get-Xml
                        $cancel = if ($xml) { $xml.SelectSingleNode("//node[@package='$app' and @resource-id='android:id/button2']") }
                        if ($cancel) { Send-Tap (Get-Box $cancel) "any" 1.2 }
                    }
                    # The transport is to be in its place again for the next reading.
                    if ($picture) { Send-Tap (Get-TopBox "artwork") "NowPlayingActivity" 1.2 }
                    if ($way) { if ($cancel) { "tried" } else { "chose" } }
                }
            }
            $tried = @()
            $slow = @()
            $amiss = @()
            $apart = @()
            foreach ($way in $ways.Keys) {
                # A second tap that comes 0.7 s after the first is one of its own. Where the device started it so late, the round says nothing, and is made again.
                for ($round = 1; $round -le 3; $round++) {
                    Show-NowPlaying
                    $state.apart = $null
                    $came = & $ways[$way] | Select-Object -Last 1
                    if (-not $came) { break }
                    $counts = $null -eq $state.apart -or $state.apart -lt 650
                    $now = Read-Music
                    if ($counts) {
                        $tried += $way
                        if ($null -ne $state.apart) { $apart += $state.apart }
                        if ($came -eq "closed") { $amiss += "$way, which closed the page again" }
                        if ($came -eq "chose") { $amiss += "$way, which chose one that nobody had read" }
                        if ($now -ne $was) { $amiss += "$way, which $(if ($now -and (Test-Same $now $was)) { 'moved the music or changed the track' } else { 'had Music play' })" }
                    }
                    if ($now -ne $was) {
                        # The rest is tried with Music as it was before: a pause can be read.
                        if (-not (Test-Same $now $was)) { $state.heard = $true; Send-Tap (Get-TopBox "play") "NowPlayingActivity" 1.5; $now = Read-Music }
                        $was = $now
                    }
                    if ($counts) { break }
                    if ($round -eq 3) { $slow += $way }
                }
            }
            $far = if ($apart.Count -gt 0) { $ends = $apart | Measure-Object -Minimum -Maximum; ", $([int]$ends.Minimum) to $([int]$ends.Maximum) ms after the first," }
            $left = if ($slow.Count -gt 0) { ". The device was too slow for two quick ones on $($slow -join ', on ')" }
            if ($amiss.Count -gt 0) { Add-Result "twice" "FAIL" "a second tap$far was taken after one on $($amiss -join ', and after one on ')$left" }
            elseif ($tried.Count -eq 0) { Add-Result "twice" "SKIP" "there was nothing to tap twice$left" }
            else { Add-Result "twice" "PASS" "the second of two taps$far did nothing after one on $($tried -join ', on ')$left" }
        }
    }

    # 12. What a finger has to hit, by the screens the run has read.
    if (Wanted "controls") { Add-Controls }
} catch {
    $state.stopped = $_.Exception.Message
    Add-Result "run" "STOP" $state.stopped
} finally {
    # 13. Whether the app ended by a fault or hung meanwhile. A run that had to stop looks as well, since that may be why.
    try {
        if ((Wanted "crashes") -and $state.process) {
            Assert-There
            $fell = Measure-Log "crash" "Process: "
            $hung = Measure-Log "events" "am_anr"
            if ($fell -gt 0 -or $hung -gt 0) { Add-Result "crashes" "FAIL" "since the run began the app ended by a fault $fell times and hung $hung times" }
            elseif ((Get-AppProcess) -ne $state.process) { Add-Result "crashes" "FAIL" "the app is another process than it was, which this run did not bring about, and Android says of no fault" }
            else { Add-Result "crashes" "PASS" "the app ran on from the start to the end$(if ($state.ended) { ', but for the one time that this run ended it' }), with no fault and no hang" }
        }
    } catch { Write-Host "      whether the app ended could not be read: $($_.Exception.Message)" }
    # Left as a listener would want it found: held as before, with Now Playing in front and nothing in the search field.
    try { Restore-Turn } catch { Write-Host "      how the screen turns could not be put back: $($_.Exception.Message)" }
    try {
        if ($state.stopped -notmatch "somebody") {
            if (Get-Front) {
                if ($state.sought) { Clear-Search }
                Show-NowPlaying
            }
            if (($SleepAfter -or -not $state.wasAwake) -and -not ($real -and (Test-Finger))) { Sh "input keyevent KEYCODE_SLEEP" | Out-Null }
        }
    } catch { Write-Host "      the tidying up stopped: $($_.Exception.Message)" }
    [pscustomobject]@{ target = $Target; began = "$began"; seconds = [int]((Get-Date) - $started).TotalSeconds; stopped = $state.stopped; checks = $script:results.ToArray() } | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $Out "results.json")
}
$passed = @($script:results | Where-Object { $_.Result -eq "PASS" }).Count
$failed = @($script:results | Where-Object { $_.Result -in "FAIL", "STOP" }).Count
$heard = if ($state.heard) { "Music played where a second tap had it play." } else { "Nothing was played." }
Write-Host ("{0} of {1} checks passed in {2} s. {3} The results are in {4}" -f $passed, $script:results.Count, [int]((Get-Date) - $started).TotalSeconds, $heard, $Out)
if ($failed -gt 0) { exit 1 }
