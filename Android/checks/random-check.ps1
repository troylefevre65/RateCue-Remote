# SPDX-License-Identifier: GPL-3.0-only
#
# Touches the app at random on an emulator, some four thousand times over, and says whether it ran on.
# Android's own "monkey" does the touching: taps, swipes, keys, turns of the screen, and ways out of
# the app and back. The stand-in stumbles at random meanwhile. Music quits and opens there, falls
# silent or halts, the connection is cut, a new helper takes the place of the one that was there, a
# search or the lyrics do not answer, and the helper is one of another age. Most of what goes wrong
# is put right again some seconds later, so the app meets both.
#
#   random-check.ps1 -Serial emulator-5554 -Commands FILE -Said SAID
#
# FILE is the one that the stand-in follows (--commands), and SAID the one that its output goes to.
#
# ON AN EMULATOR ALONE, AND AGAINST THE STAND-IN ALONE. A random touch can forget a pairing, and can
# type an address or a pairing's digits. So the emulator's network is turned off first, and nothing
# is touched while a packet still gets out of it. What the app reaches then is the stand-in, over
# the port that adb hands through, and nobody else in the house. At the end the network is on again.
#
# Each run has a number, and the same number gives the same touches and the same stumbling. When the
# two meet is not the same twice, since both go by the clock. So a fault is looked for again with
# its number, and may take a few runs to come back.
param(
    [ValidatePattern("^emulator-\d+$")][string]$Serial = "emulator-5554",
    [Parameter(Mandatory)][string]$Commands,
    [Parameter(Mandatory)][string]$Said,
    # The port that the stand-in listens on.
    [int]$Port = 47826,
    # How many runs, how many events each has, and the number of the first. Android counts a tap as two events, a finger down and
    # a finger up. A run of 4000 has about 1080 touches besides its keys and turns, and takes under two minutes.
    [ValidateRange(1, 200)][int]$Runs = 4,
    [ValidateRange(100, 50000)][int]$Events = 4000,
    [ValidateRange(1, 1000000)][int]$Seed = 1,
    [string]$Out = (Join-Path ([System.IO.Path]::GetTempPath()) "ratecue-random-check")
)
$ErrorActionPreference = "Stop"
$Target = "emulator"
$Only = @()
$checks = "alone", "touched", "crashes"
. (Join-Path $PSScriptRoot "device.ps1")
$started = Get-Date

# ---- the emulator's network ----------------------------------------------------------------

# True when a packet gets out of the emulator: its gateway or its name server answers.
function Test-Out { ((Sh "ping -c 1 -W 2 10.0.2.2; ping -c 1 -W 2 10.0.2.3") -join " ") -match "bytes from" }

# Wi-Fi and mobile data off or on. Where the shell is root, as on an image without Google Play, a
# firewall besides: Android 6 keeps a way out when both are off. adb's own port stays open, and so
# does the way within the emulator, by which the app has the stand-in. Android changes rules of its
# own as its network goes off, and refuses one that comes at that moment, unless it waits (-w). So
# they are read again. Without the one for the way within, the app has nobody, and says so rightly.
function Set-Network([bool]$on) {
    $way = if ($on) { "enable" } else { "disable" }
    Sh "svc wifi $way; svc data $way" | Out-Null
    if (((Sh "id") -join "") -notmatch "uid=0\(") { return }
    foreach ($table in "iptables", "ip6tables") {
        Sh "$table -w -F OUTPUT" | Out-Null
        if ($on) { continue }
        Sh "$table -w -A OUTPUT -o lo -j ACCEPT; $table -w -A OUTPUT -p tcp --sport 5555 -j ACCEPT; $table -w -A OUTPUT -j DROP" | Out-Null
        $rules = (Sh "$table -w -S OUTPUT") -join "; "
        if ($rules -notmatch "-o lo -j ACCEPT.*-j DROP") { throw "Android did not take the rules that cut the emulator off from the house and leave it the stand-in. $table has: $rules. Nothing was touched." }
    }
}

# Turns the network off and makes sure of it. A test that never finds a network tells nothing, so a packet has to get out first.
function Set-Alone {
    Set-Network $true
    for ($i = 0; $i -lt 15 -and -not (Test-Out); $i++) { Start-Sleep -Seconds 1 }
    if (-not (Test-Out)) { throw "No packet gets out of the emulator with its network on, so there is no telling when it is off. Nothing was touched." }
    Set-Network $false
    for ($i = 0; $i -lt 10 -and (Test-Out); $i++) { Start-Sleep -Seconds 1 }
    if (Test-Out) { throw "The emulator still has a network. Nothing was touched." }
}

# ---- the stand-in --------------------------------------------------------------------------

# What goes wrong, and for most of it what puts it right and within how many seconds at most.
# "|" stands between the lines of which one is taken, and "#2-9" for a whole number from 2 to 9.
$stumbles = @(
    @("cut"), @("cut"), @("anew"), @("anew #0-4"), @("falls"), @("falls #0-4"), @("next"), @("play"), @("play|pause|next|back|previous"), @("seek #0-300"),
    @("music quit", "music open", 9), @("music silent", "music answer", 9), @("music halts", "play", 8), @("music halts twice", "next", 8),
    @("music slips #100-2500"), @("music goeson|music stays"), @("music shut", "music opens", 9), @("music opens #1-6 #0-5"),
    @("volume #0-100", "volume 100", 9), @("level #20-180", "level own", 9), @("level said|level unsaid"),
    @("master -#4-24 -#0-3", "master own", 9), @("master said|master unsaid"),
    @("shuffle on|shuffle off"), @("repeat off|repeat one|repeat all"), @("star on|star off|star unsaid|star said|star slow|star quick"),
    @("adding refused|adding late|adding unseen", "adding taken", 12), @("window shut|window withheld", "window open", 12),
    @("pictures off", "pictures on", 9), @("covers off", "covers on", 9), @("search down", "search up", 9), @("search limit #2-9"),
    @("originals late #1-9"), @("originals on|originals off"), @("library large", "library small", 14), @("library add"),
    @("lyrics timed|lyrics plain|lyrics none|lyrics unsung"), @("lyrics down #2-9"), @("lyrics late #1-8", "lyrics prompt", 12), @("lyrics forgotten"), @("lyrics nobody", "lyrics timed", 12),
    @("upnext account|upnext refused|upnext unpaired", "upnext music", 12), @("upnext late", "upnext prompt", 12),
    @("updates none|updates helper|updates app|updates both|updates off|updates down|updates limited"),
    @("home given|home all|home off|home refused|home unregistered|home down|home empty"), @("stations kept|stations none"),
    @("ratecue quit", "ratecue open", 9), @("report verified|report confirmed|report reported|report estimated"), @("switcher on|switcher off"),
    @("device bits 16|device bits 24|device bits 32|device bits unsaid", "device bits every", 12), @("device stays", "device follows", 12), @("match said|match unsaid"),
    @("lag #0-2500", "lag 150", 12), @("pace #50-2500", "pace 900", 12),
    # A helper of another age is met at the next hello, so the connection is cut after each of the two.
    @("helper older|helper lists|helper shuffles|helper next|helper home|helper newer|helper artists|helper covers|helper star|helper adds|helper updates|helper stations|helper onalready", "helper lyrics", 14, "cut"),
    @("helper upnext|helper goesby|helper straight|helper opens|helper editions|helper everyline|helper levels|helper matches|helper goespast|helper masters|helper tellsofstations", "helper lyrics", 14, "cut")
)

# One line of a stumble, with what is left to chance in it chosen.
function Get-Line([string]$form) {
    $lines = $form -split "\|"
    [regex]::Replace($lines[$chance.Next($lines.Count)], "#(\d+)-(\d+)", { param($m) "$($chance.Next([int]$m.Groups[1].Value, [int]$m.Groups[2].Value + 1))" })
}

# Everything as a stand-in has it at first, for as much of it as a stumble leaves behind.
function Restore-StandIn {
    Tell "helper lyrics", "music open", "music answer", "music opens", "music stays", "window open", "adding taken", "search up", "originals on", "covers on", "pictures on", "library small", "lyrics timed", "lyrics prompt",
        "upnext music", "upnext prompt", "updates none", "home given", "stations none", "ratecue open", "report verified", "switcher off", "device bits every", "device follows", "match said", "level said", "level own", "master said", "master own",
        "volume 100", "star said", "star quick", "repeat off", "shuffle off", "lag 150", "pace 900", "play"
}

# ---- the app -------------------------------------------------------------------------------

function Test-Connected { $xml = Get-Xml 2; [bool]($xml -and $xml.SelectSingleNode("//node[@package='$app' and starts-with(@text, 'Connected to ')]")) }

# Has the app connected with the stand-in, by a new pairing where a touch has forgotten the old one. The stand-in pauses for it: Android gives no words of a screen on which the position moves.
function Connect-App {
    Tell "pause"
    # The last touches can leave Android's own panel drawn half down, where the command that forbids it is not known. It has the keys then, and the app beneath it is not in front.
    Sh "cmd statusbar collapse || service call statusbar 2" | Out-Null
    Start-App
    Start-Sleep -Seconds 4
    if (Test-Connected) { return }
    Tell "pair"
    Start-Sleep -Seconds 2
    $link = @(Select-String -Path $Said -Pattern "ratecue-remote://pair\?\S+" -AllMatches | ForEach-Object { $_.Matches.Value })[-1]
    if (-not $link) { throw "The stand-in opened no pairing. Is $Said where its output goes?" }
    $link = $link -replace "host=[^&]*", "host=127.0.0.1"
    Sh "am force-stop $app; am start -a android.intent.action.VIEW -d '$link' $app" | Out-Null
    Start-Sleep -Seconds 4
    $yes = Get-Box (Find-Id (Get-Xml) "confirm_yes")
    if ($yes) { Sh "input tap $($yes.X) $($yes.Y)" | Out-Null; Start-Sleep -Seconds 4 }
    Start-App
    Start-Sleep -Seconds 3
    if (-not (Test-Connected)) { throw "The app did not connect with the stand-in. A stand-in takes 16 remotes: `"handsets`" lists them, and `"forget ID`" removes one." }
}

# So many lines at most, from the first that has the pattern on, or from the last that has it.
function Get-Part([string[]]$lines, [string]$pattern, [int]$most, [switch]$last) {
    $at = @($lines | Select-String -Pattern $pattern | ForEach-Object LineNumber)
    if ($at) { $lines | Select-Object -Skip ($at[$(if ($last) { -1 } else { 0 })] - 1) -First $most }
}

# Keeps what there is to go by of a fault or a hang, another app's among them, or where the app does not come to the front: what Android
# wrote down, which window has the keys, what is in front, and what is on the screen. A hang has nothing in the log of faults. Of the hangs
# that Android keeps it takes the last, from its head on, which says when and why it was one and what the app was at. Android keeps those of
# its own apps by themselves. The log is taken without monkey's own lines: after a hang these say what memory each program has, and there
# are hundreds. The app is ended then, so that the next run does not begin with one that hangs.
function Save-Trouble([int]$run) {
    $of = [ordered]@{
        "The log of faults" = { Sh "logcat -b crash -d" }
        "The last hang" = { Get-Part (Sh "dumpsys dropbox --print data_app_anr") "^={20,}" 900 -last }
        "The last hang of one of Android's own apps" = { Get-Part (Sh "dumpsys dropbox --print system_app_anr") "^={20,}" 900 -last }
        "The windows and the keys" = { Get-Part (Sh "dumpsys input") "^\s*Input Dispatcher State" 300 }
        "What is in front" = { Sh "(dumpsys window windows; dumpsys window displays) | grep -E 'mCurrentFocus|mFocusedApp'; dumpsys activity activities | grep -E 'ResumedActivity|mFocusedActivity|Hist #'; dumpsys power | grep mWakefulness=" }
        "What Android did with the screens" = { Sh "logcat -b events -d -v time | grep -E '/(am|wm|input)_' | tail -n 200" }
        "The last of the log" = { Sh "logcat -d -v time | grep -v Monkey | tail -n 600" }
    }
    $of.Keys | ForEach-Object { "==== $_"; & $of[$_] } | Set-Content (Join-Path $Out "trouble-$run.txt")
    Sh "screencap -p /sdcard/rcr-trouble.png" | Out-Null
    & $adb @sel pull /sdcard/rcr-trouble.png (Join-Path $Out "trouble-$run.png") 2>&1 | Out-Null
    Sh "rm -f /sdcard/rcr-trouble.png; am force-stop $app" | Out-Null
}

# Ends the reading of the touchscreen at the emulator first, so that nothing of what was read is lost on the way.
function Stop-Reader {
    if (-not $script:reader) { return }
    Sh "pkill getevent" | Out-Null
    if (-not $script:reader.WaitForExit(5000)) { Stop-Process -Id $script:reader.Id -Force -ErrorAction SilentlyContinue }
    $script:reader = $null
}

# The share of each kind of touch. None is of the keys for the volume, for Home or for a call. "appswitch" leaves the app and comes back to it.
$kinds = "--pct-touch 58 --pct-motion 14 --pct-trackball 0 --pct-syskeys 0 --pct-nav 6 --pct-majornav 6 --pct-appswitch 4 --pct-rotation 4 --pct-flip 0 --pct-pinchzoom 4 --pct-anyevent 4"

$sent = 0
$fingers = 0
$fell = 0
$reached = New-Object System.Collections.Generic.SortedSet[string]
$stopped = $null
$turns = $null
$reader = $null
try {
    Assert-There
    if (-not (Test-Path $Commands)) { throw "There is no file $Commands for the stand-in to follow." }
    if (-not (Test-Path $Said)) { throw "There is no file $Said with what the stand-in says." }
    Wake | Out-Null
    # Android's "monkey" leaves a screen that turns by itself. How it was is put back at the end.
    $turns = @("accelerometer_rotation", "user_rotation" | ForEach-Object { "$_ $(((Sh "settings get system $_") -join '').Trim())" } | Where-Object { $_ -match " \d$" })
    # Since Android 16 that tool touches through a touchscreen of its own, "Monkey touch", and writes none of those touches down. They are read from that screen then.
    $ownScreen = [int](((Sh "getprop ro.build.version.sdk") -join "").Trim()) -ge 36
    & $adb @sel reverse "tcp:$Port" "tcp:$Port" 2>$null | Out-Null
    Set-Alone
    # A finger drawn down from the top would open Android's own panel, where the network can be turned on. An older Android does not know this command.
    Sh "cmd statusbar send-disable-flag statusbar-expansion" | Out-Null
    Add-Result "alone" "PASS" "a packet got out of the emulator, and none since its network is off. The app has the stand-in, and nobody else"

    for ($run = $Seed; $run -lt $Seed + $Runs; $run++) {
        Restore-StandIn
        Connect-App
        Tell "play"
        Sh "logcat -c; logcat -b crash -c" | Out-Null
        $file = Join-Path $Out "touches-$run.txt"
        $screen = Join-Path $Out "screen-$run.txt"
        if ($ownScreen) {
            $reader = Start-Process -FilePath $adb -ArgumentList (@($sel) + "shell", "`"getevent -l`"") -RedirectStandardOutput $screen -NoNewWindow -PassThru
            Start-Sleep -Milliseconds 500
        }
        $monkey = Start-Process -FilePath $adb -ArgumentList (@($sel) + "shell", "`"monkey -p $app -s $run --throttle 60 $kinds -v $Events 2>&1`"") -RedirectStandardOutput $file -NoNewWindow -PassThru
        $chance = New-Object System.Random $run
        $due = New-Object System.Collections.Generic.List[object]
        while (-not $monkey.HasExited) {
            foreach ($one in @($due | Where-Object { $_.At -le (Get-Date) })) { Tell $one.Lines; $null = $due.Remove($one) }
            $form, $mend, $within, $then = $stumbles[$chance.Next($stumbles.Count)]
            Tell (@(Get-Line $form) + @($then | Where-Object { $_ }))
            if ($mend) { $due.Add([pscustomobject]@{ At = (Get-Date).AddSeconds(2 + $chance.NextDouble() * ($within - 2)); Lines = @($mend) + @($then | Where-Object { $_ }) }) }
            Start-Sleep -Milliseconds (700 + $chance.Next(3000))
        }
        $lines = @(Get-Content $file)
        $count = if (($lines -join " ") -match "Events injected: (\d+)") { [int]$Matches[1] } else { 0 }
        $sent += $count
        $downs = if ($ownScreen) {
            Stop-Reader
            @(Get-Content $screen | Where-Object { $_ -match "\bBTN_TOUCH\s+DOWN\b" }).Count
        } else { @($lines | Where-Object { $_ -match "^:Sending Touch \(ACTION_DOWN\)" }).Count }
        $fingers += $downs
        foreach ($line in $lines) { if ($line -match "Allowing start of Intent.*cmp=$([regex]::Escape($app))/\.(\w+)Activity") { $null = $reached.Add($Matches[1]) } }
        $ends = @(Sh "logcat -b crash -d" | Where-Object { $_ -match "Process: $([regex]::Escape($app))" }).Count
        $hangs = @(Sh "logcat -d" | Where-Object { $_ -match "ANR in $([regex]::Escape($app))" }).Count
        if ($ends + $hangs -gt 0) {
            $fell++
            Save-Trouble $run
            Write-Host "      run ${run}: the app ended by a fault $ends times and hung $hangs times. What Android has of it is in trouble-$run.txt, and the screen in trouble-$run.png"
        } elseif ($count -lt $Events) {
            # Android's tool ends with the first app that falls over or hangs, whichever it is. A media key can open the music player of the
            # emulator's own, and a finger at the bottom edge can bring another app to the front that was open before.
            $other = if (($lines -join "`n") -match "(?m)^// (CRASH|NOT RESPONDING): (\S+)") { ", but by $(if ($Matches[1] -eq "CRASH") { "one" } else { "a hang" }) of $($Matches[2]). `"pm disable-user --user 0 $($Matches[2])`" keeps that out" } else { "" }
            throw "Run $run ended after $count of $Events events, and not by a fault of the app$other. What was sent is in touches-$run.txt."
        }
        if ($downs -eq 0) { throw "Android gives no touch for run $run, so there is no telling whether the app was touched at all. What there is of the run is in $(if ($ownScreen) { "screen-$run.txt and " })touches-$run.txt." }
        if (Test-Out) { throw "The emulator had a network again after run $run, and the runs stopped there." }
    }
    Add-Result "touched" "PASS" "$fingers touches among $sent events in $Runs runs, from number $Seed on. The screens that were opened: $($reached -join ', ')"
} catch {
    $stopped = $_.Exception.Message
    Add-Result "run" "STOP" $stopped
    if ($stopped -match "come to the front|did not connect|not by a fault of the app") {
        Save-Trouble $run
        Write-Host "      what Android has of it is in trouble-$run.txt, and the screen in trouble-$run.png"
    }
} finally {
    if ($fell -gt 0) { Add-Result "crashes" "FAIL" "the app ended by a fault or hung in $fell runs" }
    elseif ($sent -gt 0) { Add-Result "crashes" "PASS" "Android has noted neither a fault nor a hang of the app" }
    try {
        Stop-Reader
        if ($sent -gt 0) { Restore-StandIn }
        Sh "am force-stop $app; cmd statusbar send-disable-flag none" | Out-Null
        foreach ($turn in $turns) { Sh "settings put system $turn" | Out-Null }
        Set-Network $true
    } catch { Write-Host "      what was changed for the run was not all put back: $($_.Exception.Message)" }
    [pscustomobject]@{ seconds = [int]((Get-Date) - $started).TotalSeconds; events = $sent; touches = $fingers; stopped = $stopped; checks = $script:results.ToArray() } | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $Out "results.json")
}
$passed = @($script:results | Where-Object { $_.Result -eq "PASS" }).Count
Write-Host ("{0} of {1} checks passed in {2} s. The results are in {3}" -f $passed, $script:results.Count, [int]((Get-Date) - $started).TotalSeconds, $Out)
if ($passed -lt $script:results.Count) { exit 1 }
