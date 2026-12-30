# SPDX-License-Identifier: GPL-3.0-only
#
# Takes the captures that the pictures in this folder are made of, and puts them together: on three
# emulators that have the app, each paired with one stand-in that has this folder's made-up music.
# README.md beside it has what is to run first.
#
#   take-pictures.ps1 -Commands FILE -Phone emulator-5554 -Tablet emulator-5556 -SmallTablet emulator-5558
#
# IT IS FOR EMULATORS ALONE. It plays, turns the screen, draws the small tablet's screen twice as
# fine, and has Android show a status bar for pictures, with a full battery at half past nine. All of
# that is put back at the end, and the small tablet's app is left with Presentation Mode on. It taps
# as the checks do, only with the app in front.
#
# The longest part takes a minute and a half. It ends at the first screen that has not on it what it
# looks for. How a picture looks is for a person to say, before it goes anywhere.
param(
    # The file the stand-in was given with --commands.
    [Parameter(Mandatory = $true)][string]$Commands,
    # A phone of 1080 by 2400.
    [string]$Phone = "emulator-5554",
    # A tablet that lies on its side, of 2560 by 1600.
    [string]$Tablet = "emulator-5556",
    # A tablet of 800 by 1340 at 213 dpi, which is one of 8.7 inches.
    [string]$SmallTablet = "emulator-5558",
    # Where the captures go. The pictures made of them go to the folder this script is in.
    [string]$Out = (Join-Path ([System.IO.Path]::GetTempPath()) "ratecue-remote-captures"),
    # Which parts to do, by the names in $checks below. All of them when none is given.
    [string[]]$Only = @()
)
$ErrorActionPreference = "Stop"
# Asked before anything is sent anywhere: a phone or a tablet that somebody has is none of these.
foreach ($name in $Phone, $Tablet, $SmallTablet) { if ($name -notmatch "^emulator-\d+$") { throw "STOP: $name is not an emulator." } }
$checks = "phone", "tablet", "small-tablet", "lyrics", "devices", "front-page", "compose"
$Target = "emulator"
$Serial = $Phone
. (Join-Path $PSScriptRoot "../checks/device.ps1")

# A command to the stand-in, which looks at the file five times a second.
function Send-StandIn([string]$line) {
    Add-Content -LiteralPath $Commands -Value $line -Encoding ascii
    Start-Sleep -Milliseconds 500
}

# From here on this emulator is meant. A picture's bar at the top has nothing of the computer's day on it.
function Use-Emulator([string]$name, [string]$size = "", [int]$fine = 0) {
    $script:sel = @("-s", $name)
    Assert-There
    if ($size) { Sh "wm size $size; wm density $fine" | Out-Null; Start-Sleep -Seconds 3 }
    $script:density = $null
    Sh "input keyevent KEYCODE_WAKEUP; wm dismiss-keyguard; settings put system accelerometer_rotation 0; settings put secure immersive_mode_confirmations confirmed; settings put global sysui_demo_allowed 1" | Out-Null
    $bar = "enter", "clock -e hhmm 0930", "battery -e level 100 -e plugged false", "network -e wifi show -e level 4 -e fully true", "network -e mobile hide", "notifications -e visible false"
    # Android's own notices have marks of theirs beside the clock, whatever the bar was told. They are put away for two hours.
    Sh "dumpsys notification --noredact" | Select-String "^ *NotificationRecord\(.* key=([^ ]+): Notification\(" | ForEach-Object { Sh "cmd notification snooze --for 7200000 '$($_.Matches[0].Groups[1].Value)'" | Out-Null }
    # Out of it first: told the same things a second time, the bar can show the Wi-Fi's sign twice.
    Sh "am broadcast -a com.android.systemui.demo -e command exit" | Out-Null
    Sh (@($bar | ForEach-Object { "am broadcast -a com.android.systemui.demo -e command $_" }) -join "; ") | Out-Null
    Send-StandIn "pause"
    Start-App
    Show-NowPlaying
    Set-Details $false
}

function Reset-Emulator([string]$size = "") {
    Sh "am broadcast -a com.android.systemui.demo -e command exit; settings put system user_rotation 0" | Out-Null
    if ($size) { Sh "wm size reset; wm density reset" | Out-Null }
}

function Find-Words($xml, [string]$words) { if ($xml) { $xml.SelectSingleNode("//node[@text='$words']") } }

# Taps what has these words on it, further down the list where it is not in sight.
function Send-TapOn([string]$words, [double]$wait = 0.7) {
    for ($look = 1; $look -le 6; $look++) {
        $box = Get-Box (Find-Words (Get-Xml) $words)
        if ($box) { Send-Tap $box "any" $wait; return }
        if ($look -gt 2) { Assert-Safe "any"; Send-SwipeUp; Set-Mine }
        Start-Sleep -Seconds 1
    }
    throw "STOP: there is no '$words' on the screen."
}

# Taps what the app's code calls this.
function Send-TapAt([string]$id, [double]$wait = 1) { Send-Tap (Get-TopBox $id) "any" $wait }

# What a tap on the format opens stays open until the next one.
function Set-Details([bool]$open) { if ([bool](Find-View (Get-Views) "format_details") -ne $open) { Send-TapAt "format" } }

# A tap that plays, and the pause after it: a screen's words cannot be read while a track plays.
function Send-Play([string]$words) { Send-TapOn $words 1; Send-StandIn "pause" }

function Search-AppleMusic([string]$word) {
    if (Find-View (Get-Views) "library") { Send-TapAt "library" }
    Send-TapOn "Apple Music"
    if (Find-View (Get-Views) "search_clear") { Send-TapAt "search_clear" }
    Send-TapAt "search"
    Sh "input text $word; input keyevent KEYCODE_ENTER" | Out-Null
    Set-Mine
    Start-Sleep -Seconds 1
    Hide-Keyboard
}

# The screen in front as it is now.
function Save-Screen([string]$name) {
    Sh "screencap -p /sdcard/rcr-picture.png" | Out-Null
    & $adb @sel pull /sdcard/rcr-picture.png (Join-Path $Out "$name.png") 2>&1 | Out-Null
    Sh "rm -f /sdcard/rcr-picture.png" | Out-Null
    Write-Host "$name"
}

# The screen in front, with this track playing on it from this second on for so many seconds. Another
# emulator that is at the same track can be had at the same moment.
function Save-Capture([string]$name, [string]$track, [int]$from, [int]$for = 3, [string]$beside = "", [string]$besideName = "") {
    if (-not (Find-Words (Get-Xml) $track)) { throw "STOP: $name was to have '$track' on it." }
    Send-StandIn "seek $from"
    Send-StandIn "play"
    Start-Sleep -Seconds $for
    Save-Screen $name
    if ($beside) { $script:sel = @("-s", $beside); Save-Screen $besideName }
    Send-StandIn "pause"
}

# The phone and the tablet at the same second of one track, which a search on the tablet has found.
function Save-Pair([string]$name, [string]$word, [string]$track, [string]$master) {
    try {
        Use-Emulator $Phone
        Use-Emulator $Tablet
        Send-StandIn "master $master"
        Search-AppleMusic $word
        Send-Play $track
        Save-Capture "$name-tablet" $track 71 -beside $Phone -besideName "$name-phone"
    } finally { foreach ($one in $Phone, $Tablet) { $script:sel = @("-s", $one); Reset-Emulator } }
}

# Sees to it that Presentation Mode is on in Settings, and goes back to Now Playing.
function Show-PresentationMode {
    Open-Settings
    for ($look = 1; $look -le 8; $look++) {
        $switch = Find-Id (Get-Xml) "presentation"
        if ($switch) { break }
        Assert-Safe "SettingsActivity"
        Send-SwipeUp
        Set-Mine
        Start-Sleep -Milliseconds 500
    }
    if (-not $switch) { throw "STOP: Settings has no switch for Presentation Mode." }
    if ($switch.checked -ne "true") { Send-Tap (Get-Box $switch) "SettingsActivity" 1 }
    Send-Back
}

# Opens the page with the words of the track. It asks its question once on each device, and here the answer is yes: the words are the stand-in's own.
function Show-Lyrics {
    Show-NowPlaying
    Send-TapAt "lyrics" 1.5
    $yes = (Get-Xml).SelectSingleNode("//node[@resource-id='android:id/button1']")
    if ($yes) { Send-Tap (Get-Box $yes) "any" 1.5 }
    if (-not (Find-Id (Get-Xml) "lyrics_words")) { throw "STOP: the page with the words did not open." }
}

if (Wanted "phone") {
    try {
        Use-Emulator $Phone
        Send-StandIn "master -17.2 -1.3 -11.4"
        Send-TapAt "library"
        Send-TapOn "Playlists"
        Send-TapOn "Late, with the Lamps Low"
        Send-Play "Play playlist"
        Send-Back
        Search-AppleMusic "light"
        Save-Capture "phone-search" "First Light" 74
        Send-Tap (Get-Rows (Get-Xml) | Where-Object { $_.Title -eq "Lamplight Shuffle" }).More "any"
        # What the app says of a song that was put next is gone after four seconds.
        Send-TapOn "Play next" 5
        Show-NowPlaying
        Send-TapAt "up_next_top"
        Save-Capture "phone-up-next" "Lamplight Shuffle" 82
        Send-Back
        Set-Details $true
        Save-Capture "phone-format" "First Light" 96
        Set-Details $false
        Send-StandIn "master -6.1 0.8 -2.5"
        Send-TapAt "library"
        Send-TapAt "search_clear"
        Hide-Keyboard
        Send-Play "The Tin Lanterns and Others"
        Send-StandIn "next"
        Show-NowPlaying
        Save-Capture "phone-loud" "Signal Fires" 48
    } finally { Reset-Emulator }
}

if (Wanted "tablet") {
    try {
        Use-Emulator $Tablet
        Send-StandIn "master -16.4 -0.8 -10.9"
        Search-AppleMusic "rain"
        Send-Play "Ring Road in the Rain"
        Save-Capture "tablet-side" "Ring Road in the Rain" 88
    } finally { Reset-Emulator }
}

if (Wanted "small-tablet") {
    try {
        Use-Emulator $SmallTablet "1600x2680" 426
        Send-StandIn "master -15.1 -0.7 -10.2"
        Search-AppleMusic "lamplight"
        Send-Play "Lamplight Shuffle"
        Show-NowPlaying
        Save-Capture "tablet-upright" "Lamplight Shuffle" 66
        Send-StandIn "master -18.4 -1.6 -12.2"
        Search-AppleMusic "crossing"
        Send-Play "Night Crossing"
        Show-PresentationMode
        Sh "settings put system user_rotation 1" | Out-Null
        Start-Sleep -Seconds 2
        # The mode begins when a track has played for fifteen seconds with no touch.
        Save-Capture "tablet-presentation" "Night Crossing" 57 18
    } finally { Reset-Emulator "1600x2680" }
}

if (Wanted "lyrics") {
    Send-StandIn "helper lyrics"
    Send-StandIn "lyrics timed"
    try {
        Use-Emulator $Tablet
        Send-StandIn "master -17.2 -1.3 -11.4"
        Search-AppleMusic "light"
        Send-Play "First Light"
        Show-Lyrics
        Save-Capture "lyrics-side" "First Light" 20
        Send-Back
    } finally { Reset-Emulator }
    try {
        Use-Emulator $SmallTablet "1600x2680" 426
        Send-StandIn "master -18.4 -1.6 -12.2"
        Search-AppleMusic "crossing"
        Send-Play "Night Crossing"
        Show-Lyrics
        Save-Capture "lyrics-upright" "Night Crossing" 64
        Send-Back
    } finally { Reset-Emulator "1600x2680" }
}

if (Wanted "devices") { Save-Pair "devices" "rain" "Waltz for a Rainy Sunday" "-18.9 -2.4 -13.0" }

# No picture in this folder is made of these two. They are for the front page's, which has all devices
# at this second of this track, and is put together on the development Mac.
if (Wanted "front-page") { Save-Pair "first-light" "light" "First Light" "-17.2 -1.3 -11.4" }

if (Wanted "compose") {
    foreach ($picture in "devices", "phone", "tablet", "lyrics") {
        & node (Join-Path $PSScriptRoot "render.js") "android-$picture" $Out (Join-Path $PSScriptRoot "$picture.jpg")
        if ($LASTEXITCODE -ne 0) { throw "STOP: the $picture picture was not put together." }
    }
}
