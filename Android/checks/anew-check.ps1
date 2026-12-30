# SPDX-License-Identifier: GPL-3.0-only
#
# Has the helper put on the Mac anew under one page of the app after the other, as an update does it:
# it says goodbye, for a second or two nobody is there, and then a new one is, which knows the same
# remotes and has nothing looked up. Three things are looked at.
#
# "Left alone": nobody touches the app. It has to be connected again by itself, as the same process,
# with the page as it was: the same words in the same places. That is tried once as well with a
# helper that falls over and says no goodbye.
# "Asked meanwhile": something is opened or searched for while nobody is there to ask. It has to come
# by itself once the new helper is there.
# "Tapped meanwhile": Play, the next track, the star, a song and a way to play one are tapped while
# nobody is there. Nothing of that may come about later. Nor may a choice that the old helper had
# begun be sent to the new one.
#
#   anew-check.ps1 -Serial emulator-5554 -Commands FILE -Said SAID
#
# FILE is the one that the stand-in follows (--commands), and SAID the one that its output goes to.
#
# ON AN EMULATOR ALONE, AND AGAINST THE STAND-IN ALONE. A tap that came about after all would play or
# move the music there. The app has to be paired with the stand-in before.
param(
    [ValidatePattern("^emulator-\d+$")][string]$Serial = "emulator-5554",
    [Parameter(Mandatory)][string]$Commands,
    [Parameter(Mandatory)][string]$Said,
    # The port that the stand-in listens on.
    [int]$Port = 47826,
    # For how many seconds nobody is there. The helper on the Hi-Fi Mac took one or two.
    [ValidateRange(0.2, 30)][double]$Away = 1.3,
    # Which checks to run, by the names in $checks below. All of them when none is given.
    [string[]]$Only = @(),
    [string]$Out = (Join-Path ([System.IO.Path]::GetTempPath()) "ratecue-anew-check"),
    # Keeps a picture of each page as it was found again.
    [switch]$Shots
)
$ErrorActionPreference = "Stop"
$Target = "emulator"
$alone = "now-playing", "star", "format", "up-next", "start-page", "songs", "question", "album", "artist", "library", "part", "playlist", "settings", "lyrics"
$asked = "asked-search", "asked-album", "asked-part", "asked-lyrics"
$tapped = "adding", "tapped-play", "tapped-next", "tapped-star", "tapped-song", "tapped-choice", "under-way"
$checks = $alone + "fallen" + $asked + $tapped + "crashes"
. (Join-Path $PSScriptRoot "device.ps1")
$state = [ordered]@{ sought = ""; shots = 0; process = $null; stopped = $null; slowest = 0; times = 0 }
$started = Get-Date

# ---- the stand-in --------------------------------------------------------------------------

function Get-Said { @(Get-Content $Said) }

# Waits until the stand-in has said something that it had not said by a line of this number. Gives back that line, or nothing.
function Wait-Said([int]$from, [string]$pattern, [double]$seconds) {
    $until = (Get-Date).AddSeconds($seconds)
    while ($true) {
        $line = Get-Said | Select-Object -Skip $from | Where-Object { $_ -match $pattern } | Select-Object -First 1
        if ($line -or (Get-Date) -ge $until) { return $line }
        Start-Sleep -Milliseconds 150
    }
}

# Waits until the app has said hello to a helper that was put there anew, and notes how long after that one began to listen it was.
function Wait-Back([int]$from) {
    $line = Wait-Said $from "said hello .* back (\d+) ms after the new helper" 30
    if (-not $line) { throw "the app did not say hello to the new helper within 30 s" }
    $took = [int]([regex]::Match($line, "back (\d+) ms after the new helper").Groups[1].Value)
    $state.times++
    if ($took -gt $state.slowest) { $state.slowest = $took }
    $took
}

# What a remote had the stand-in do, by its own words. What it only asked for is not in it: a picture, a cover, a list, the words of a track.
$acts = "A remote asked for (play|pause|next|previous|back|seek)|A remote asked for Music|A remote marked|A remote took the star|^\s*Play \d+:|^\s*Play next:|Music's (shuffle|repeat) was|to a playlist|A station was chosen"

# ---- the app -------------------------------------------------------------------------------

# All that stands on the screen: what the app's code calls each view, what it says and how it stands, and where it is.
# Whether a list's line can be touched is left out, and such a line has no name. Android's own list says it of a line only when something
# was reading the screen as the line was made, and this script reads it for a moment at a time. A time of the day is left out too: in
# Settings it is when the Mac last looked for updates, and a new helper looks as it starts.
function Read-All {
    $xml = Get-Xml 4
    if (-not $xml) { return $null }
    foreach ($node in $xml.SelectNodes("//node[@package='$app']")) {
        $box = Get-Box $node
        $id = ([string]$node.'resource-id') -replace "^.*/", ""
        [pscustomobject]@{
            Id = $id; Says = "$($node.text)|$($node.'content-desc')" -replace "\d{1,2}:\d\d\s?[AP]M", "(a time)"; Stands = "$(if ($id) { $node.enabled })|$($node.checked)|$($node.selected)"
            L = $box.L; T = $box.T; Listed = [bool]$node.SelectSingleNode("ancestor::node[@class='android.widget.ListView']")
        }
    }
}

# Keeps what stood on the page before and after, for a look at what is not as it was. The stand-in's music is made up, so its words may be kept.
function Save-Readings([string]$check, $was, $is) {
    $n = 0
    foreach ($reading in $was, $is) {
        $reading | ForEach-Object { "$($_.Id)`t$($_.Says)`t$($_.Stands)`t$($_.L),$($_.T)" } | Set-Content (Join-Path $Out "$check-$(@('before', 'after')[$n++]).txt")
    }
}

# What is not as it was, by the names of the views and never by what they say. Nothing where all is. The page with the lyrics moves by a
# little all the time, so that no screen keeps its image. Android's own list can come to rest up to 6 dp past its end, by its source, and
# is at its end once it is filled anew. Everything else is to be where it was.
function Get-Other($was, $is) {
    if (-not $is) { return "the screen could not be read" }
    if (@($was).Count -ne @($is).Count) {
        $here = @($was | ForEach-Object Id | Where-Object { $_ } | Sort-Object -Unique); $there = @($is | ForEach-Object Id | Where-Object { $_ } | Sort-Object -Unique)
        $gone = @($here | Where-Object { $there -notcontains $_ }); $new = @($there | Where-Object { $here -notcontains $_ })
        return "there are $(@($is).Count) views in place of $(@($was).Count)$(if ($gone) { ", without $($gone -join ', ')" })$(if ($new) { ", with $($new -join ', ')" })"
    }
    $other = @(); $stands = @(); $moved = 0; $listed = 0
    for ($i = 0; $i -lt @($was).Count; $i++) {
        $name = if ($is[$i].Id) { $is[$i].Id } else { "a view without a name" }
        if ($was[$i].Id -ne $is[$i].Id -or $was[$i].Says -ne $is[$i].Says) { $other += $name }
        elseif ($was[$i].Stands -ne $is[$i].Stands) { $stands += $name }
        $by = [Math]::Max([Math]::Abs($was[$i].L - $is[$i].L), [Math]::Abs($was[$i].T - $is[$i].T))
        if ($is[$i].Listed) { $listed = [Math]::Max($listed, $by) } else { $moved = [Math]::Max($moved, $by) }
    }
    if ($other) { return "other words in $(@($other | Sort-Object -Unique) -join ', ')" }
    if ($stands) { return "$(@($stands | Sort-Object -Unique) -join ', ') can be touched where it could not, or the other way round" }
    $room = if ((Get-Front) -eq "LyricsActivity") { 0.05 * (Get-Size).High } else { 2 }
    if ($moved -gt $room) { return "something is $moved pixels from where it was" }
    if ($listed -gt [Math]::Max(2, [Math]::Ceiling(6 * (Get-Density)))) { return "the list is $listed pixels from where it was" }
}

# The process, the window in front and how many screens are open, which a new helper changes nothing of.
function Get-Frame { "$(Get-AppProcess) $(Get-Front) $(@(Get-Stack).Count)" }

# Has the helper put there anew under what is open now, with nobody touching anything. What is to be there after it is what is there now, or what was read before.
# $goes is how the old one goes, by the stand-in's command: "anew" with a goodbye, and "falls" without one.
function Test-LeftAlone([string]$check, $was = @(Read-All), [string]$told = "", [string]$goes = "anew") {
    $frame = Get-Frame
    if (-not $was) { Add-Result $check "FAIL" "the page could not be read before"; return }
    $from = @(Get-Said).Count
    Tell "$goes $Away"
    $took = Wait-Back $from
    $back = Get-Date
    do { $is = @(Read-All); $other = Get-Other $was $is } while ($other -and ((Get-Date) - $back).TotalSeconds -lt 12)
    Save-Shot $check
    if ($other) { Save-Readings $check $was $is }
    $now = Get-Frame
    if ($now -ne $frame) { Add-Result $check "FAIL" "connected again $took ms after the new helper was there, and it was $frame before and is $now" }
    elseif ($other) { Add-Result $check "FAIL" "connected again $took ms after the new helper was there, and 12 s later the page is not as it was: $other" }
    else { Add-Result $check "PASS" "connected again $took ms after the new helper was there, and the page is as it was, with its $(@($was).Count) views$told" }
}

# Has nobody there for some seconds, does something at the app meanwhile, and waits until it is connected again. Gives back what the stand-in said from the goodbye on.
function Do-Meanwhile([scriptblock]$what, [double]$for = 10) {
    $from = @(Get-Said).Count
    Tell "anew $for"
    if (-not (Wait-Said $from "The helper has stopped" 5)) { throw "the stand-in did not stop" }
    Start-Sleep -Milliseconds 500
    & $what
    # The new one is not to be there before the touch has come.
    if (Wait-Said $from "The new helper listens" 0) { throw "the new helper was there before the touch was done" }
    $null = Wait-Back $from
    $from
}

# What the app says of a tap or a choice. On Now Playing the words of a choice begin with the song's name, and the name is left out. In the
# bar at the library's foot they are under it, where otherwise the artist and the album of what plays are, and those are no sentence.
function Get-Told($xml) {
    $words = @(Get-Words $xml "said")
    if ((Get-Words $xml "choice") -match ": (.*)$") { $words += $Matches[1] }
    if ((Get-Words $xml "bar_words") -match "\.$") { $words += Get-Words $xml "bar_words" }
    $words = @($words | Where-Object { $_ })
    if ($words) { ". The app said: `"$($words[0])`"" }
}

function Test-Tapped([string]$check, [string]$what, [scriptblock]$tap) {
    $words = @{}
    $from = Do-Meanwhile { & $tap; $words.told = Get-Told (Get-Xml 1) }
    Start-Sleep -Seconds 5
    $late = @(Get-Said | Select-Object -Skip $from | Where-Object { $_ -match $acts })
    $told = $words.told
    if ($late) { Add-Result $check "FAIL" "$what was tapped while nobody was there, and later the new helper was asked for something$told" }
    else { Add-Result $check "PASS" "$what was tapped while nobody was there, and the new helper was asked for nothing$told" }
}

# Nobody is there for longer than for a tap, since the page is read once more meanwhile. An app that is paired over adb holds adb up for two
# seconds with every try that finds nobody, and the script with it.
function Test-Asked-For([string]$check, [string]$what, [scriptblock]$ask, [scriptblock]$there, [double]$for = 14) {
    $seen = @{}
    $null = Do-Meanwhile { & $ask; $seen.early = [bool](& $there) } $for
    if ($seen.early) { throw "$what while nobody was there, and it was there all the same" }
    $back = Get-Date
    while (-not ($came = & $there) -and ((Get-Date) - $back).TotalSeconds -lt 20) { Start-Sleep -Milliseconds 300 }
    Save-Shot $check
    if ($came) { Add-Result $check "PASS" "$what while nobody was there, and it came by itself within $([int][Math]::Ceiling(((Get-Date) - $back).TotalSeconds)) s of the connection" }
    else { Add-Result $check "FAIL" "$what while nobody was there, and it did not come within 20 s of the connection" }
}

# The first line of the list that opens, and the first song in it, each whole in sight.
function Get-Way { @(Get-Lines @(Get-Views)) | Where-Object { $_.Opens -and $_.Whole } | Select-Object -First 1 }
function Get-Song { @(Get-Lines @(Get-Views)) | Where-Object { -not $_.Opens -and $_.Whole } | Select-Object -First 1 }
function Test-Lines { $views = @(Get-Views); @(Get-Lines $views).Count -gt 0 -and -not (Find-View $views "status") }

function Search-Songs([string]$kind, [string]$word) {
    Open-Place "place_apple_music"
    Send-Tap (Get-TopBox $kind) "any" 0.6
    if ($state.sought -ne $word) { Search-For $word }
    Wait-Lines
}

function Open-Line { $way = Get-Way; if (-not $way) { throw "no line of the list opens" }; Send-Tap $way.Box "any" 1; Wait-Lines }

# One of the library's lists, by its line on the library's own page. The artists are the first there, and the albums the second.
function Open-List([int]$line) {
    Show-NowPlaying; Open-Place "place_library"
    if ($state.sought) { Clear-Search }
    Wait-Lines
    $way = @(Get-Lines @(Get-Views)) | Where-Object { $_.Opens -and $_.Whole } | Select-Object -Skip ($line - 1) -First 1
    if (-not $way) { throw "the library has no such list" }
    Send-Tap $way.Box "any" 1; Wait-Lines
}

# How to play a song, asked by the mark at its end.
function Open-Question {
    $views = @(Get-Views)
    $list = Find-View $views "list"
    Send-Tap ($views | Where-Object { $_.Id -eq "row_more" -and $_.Shown -and $_.T -ge $list.T -and $_.B -le $list.B } | Select-Object -First 1) "any" 1
    if (-not (Test-Asked)) { throw "the mark at a song's end did not bring the ways to play it" }
}

function Close-Question { if (Test-Asked) { Sh "input keyevent KEYCODE_BACK" | Out-Null; Set-Mine; Start-Sleep -Milliseconds 700 } }

# The line for Up Next. It comes once the helper has answered, which is a moment after the track.
function Get-UpNext {
    for ($i = 0; $i -lt 10; $i++) {
        $views = Get-Views
        foreach ($id in "up_next_top", "up_next_under") { if ($line = Find-View $views $id) { return $line } }
        Start-Sleep -Milliseconds 400
    }
    throw "the line for Up Next did not come"
}

function Open-UpNext { Send-Tap (Get-UpNext) "any" 1.5 }

# Now Playing as it is at first: with the transport at its foot, and neither the format's words nor Up Next open. Up Next has words in
# place of a list where nothing comes after the track, as when a song was chosen by itself.
function Reset-NowPlaying {
    Show-NowPlaying
    $views = Get-Views
    if ((Find-View $views "up_next_list") -or (Find-View $views "up_next_instead")) { Open-UpNext; $views = Get-Views }
    if (Find-View $views "accessories") { Send-Tap (Find-View $views "artwork") "any" 0.8 }
    if (Find-View $views "format_details") { Send-Tap (Find-View $views "format") "any" 0.8 }
}

# What brings each page. One that says a word has nothing to look at on this device, and the word says why.
$pages = [ordered]@{
    "now-playing" = { Reset-NowPlaying; $null = Get-UpNext }
    "star" = { Reset-NowPlaying; Send-Tap (Get-TopBox "artwork") "any" 1.2 }
    "format" = { Reset-NowPlaying; Send-Tap (Get-TopBox "format") "any" 1.2 }
    "up-next" = { Reset-NowPlaying; Open-UpNext }
    "start-page" = { Reset-NowPlaying; Open-Place "place_apple_music"; if ($state.sought) { Clear-Search }; Wait-Lines }
    "songs" = { Search-Songs "kind_songs" "blue"; Move-List }
    "question" = { Search-Songs "kind_songs" "blue"; Open-Question }
    "album" = { Close-Question; Search-Songs "kind_albums" "blue"; Open-Line }
    "artist" = { Show-NowPlaying; Search-Songs "kind_artists" "miles"; Open-Line }
    "library" = { Open-List 2; Move-List }
    "part" = { Open-List 1; Open-Line }
    "playlist" = { Show-NowPlaying; Open-Place "place_playlists"; Wait-Lines; Open-Line }
    "settings" = { Close-Question; Open-Settings; Assert-Safe "SettingsActivity"; Send-SwipeUp; Set-Mine; Start-Sleep -Seconds 1 }
    "lyrics" = {
        Reset-NowPlaying
        $way = Find-View (Get-Views) "lyrics"
        if (-not $way) { return "a phone has no page for the lyrics" }
        Send-Tap $way "any" 2.5
        if ((Get-Front) -ne "LyricsActivity") { throw "the page with the lyrics did not open" }
        if (Find-View (Get-Views) "lyrics_instead") { throw "there are no words on the page with the lyrics" }
    }
}

# What Android has written down of the app since the run began: that it ended by a fault, or hung.
function Measure-Faults {
    @(Sh "logcat -b crash -d -v time" | Where-Object { $_ -match "^(\d\d-\d\d \d\d:\d\d:\d\d\.\d+)" -and $Matches[1] -ge $began -and $_ -match "Process: $([regex]::Escape($app))" }).Count +
    @(Sh "logcat -b events -d -v time" | Where-Object { $_ -match "^(\d\d-\d\d \d\d:\d\d:\d\d\.\d+)" -and $Matches[1] -ge $began -and $_ -match "am_anr" -and $_ -match [regex]::Escape($app) }).Count
}

# Runs one check. A page that does not come is a result too, and the rest goes on.
function Try-One([string]$check, [scriptblock]$body) {
    if (-not (Wanted $check)) { return }
    try { & $body } catch {
        if ($_.Exception.Message -match "^STOP") { throw }
        Add-Result $check "FAIL" $_.Exception.Message
        Close-Question
    }
}

try {
    Assert-There
    if (-not (Test-Path $Commands)) { throw "STOP: there is no file $Commands for the stand-in to follow." }
    if (-not (Test-Path $Said)) { throw "STOP: there is no file $Said with what the stand-in says." }
    Wake | Out-Null
    & $adb @sel reverse "tcp:$Port" "tcp:$Port" 2>$null | Out-Null
    # Android gives no words of a screen on which the position moves, so Music stands still.
    Tell "pause", "helper lyrics", "upnext music", "lyrics timed", "lyrics prompt", "home given", "pace 900", "star off"
    Sh "am force-stop $app" | Out-Null
    $began = Get-Stamp
    Start-App
    for ($i = 0; $i -lt 20 -and -not (Find-View (Get-Views) "title"); $i++) { Start-Sleep -Milliseconds 500 }
    if (-not (Find-View (Get-Views) "title")) { throw "STOP: the app shows no track. Is it paired with the stand-in, and does that run?" }
    $state.process = Get-AppProcess

    foreach ($check in $alone) {
        Try-One $check {
            $why = & $pages[$check] | Where-Object { $_ -is [string] } | Select-Object -Last 1
            if ($why) { Add-Result $check "SKIP" $why } else { Test-LeftAlone $check }
        }
    }

    Try-One "fallen" { Reset-NowPlaying; $null = Get-UpNext; Test-LeftAlone "fallen" -told ". The old one had said no goodbye" -goes "falls" }

    Try-One "asked-search" {
        Show-NowPlaying; Open-Place "place_apple_music"; Send-Tap (Get-TopBox "kind_songs") "any" 0.6; if ($state.sought) { Clear-Search }
        # The word is typed letter by letter, which takes a slow device some seconds.
        Test-Asked-For "asked-search" "a song was searched for" { Search-For "blue" } { @(Get-Rows (Get-Xml 1) | Where-Object { -not $_.Opens -and $_.Title -match "blue" }).Count -gt 0 } 20
    }
    Try-One "asked-album" {
        Search-Songs "kind_albums" "blue"
        $way = Get-Way
        Test-Asked-For "asked-album" "an album was opened" { Send-Tap $way.Box "any" 0.5 } { (Find-View (Get-Views) "album_title") -and (Test-Lines) }
    }
    Try-One "asked-part" {
        Open-List 1
        $way = Get-Way
        $title = Get-Words (Get-Xml) "part_title"
        Test-Asked-For "asked-part" "an artist of the library was opened" { Send-Tap $way.Box "any" 0.5 } { $now = Get-Words (Get-Xml) "part_title"; $now -and $now -ne $title -and (Test-Lines) }
    }
    Try-One "asked-lyrics" {
        Reset-NowPlaying
        if (-not (Find-View (Get-Views) "lyrics")) { Add-Result "asked-lyrics" "SKIP" "a phone has no page for the lyrics" }
        else {
            # The service takes its time, and the helper goes before it has answered.
            Tell "lyrics late 20", "lyrics forgotten", "next"
            Start-Sleep -Seconds 1
            Send-Tap (Get-TopBox "lyrics") "any" 1.5
            Test-Asked-For "asked-lyrics" "the words of a track were asked for just before the helper went, and" { Tell "lyrics prompt" } { $views = Get-Views; (Find-View $views "lyrics_words") -and -not (Find-View $views "lyrics_instead") }
        }
    }

    # The question belongs to the track that plays. While the app is not connected it has none, so the question is put away, and nothing is added.
    Try-One "adding" {
        Reset-NowPlaying; Send-Tap (Get-TopBox "artwork") "any" 1.5
        $was = @(Read-All)
        Send-Tap (Get-TopBox "add") "any" 1.2
        if (-not (Test-Asked)) { throw "no playlist was offered" }
        $from = @(Get-Said).Count
        Test-LeftAlone "adding" $was " and without the question that was over it"
        if (@(Get-Said | Select-Object -Skip $from | Where-Object { $_ -match $acts })) { Add-Result "adding" "FAIL" "the new helper was asked for something though nothing was chosen" }
    }
    Try-One "tapped-play" { Reset-NowPlaying; $box = Get-TopBox "play"; Test-Tapped "tapped-play" "Play" { Send-Tap $box "any" 0.3 } }
    Try-One "tapped-next" { Reset-NowPlaying; $box = Get-TopBox "next"; Test-Tapped "tapped-next" "the mark for the next track" { Send-Tap $box "any" 0.3 } }
    Try-One "tapped-star" { Reset-NowPlaying; Send-Tap (Get-TopBox "artwork") "any" 1.5; $box = Get-TopBox "star"; Test-Tapped "tapped-star" "the star" { Send-Tap $box "any" 0.3 } }
    Try-One "tapped-song" { Search-Songs "kind_songs" "blue"; $song = Get-Song; Test-Tapped "tapped-song" "a song" { Send-Tap $song.Box "any" 0.3 } }
    Try-One "tapped-choice" {
        Search-Songs "kind_songs" "blue"; Open-Question
        $box = Get-Box (Find-Id (Get-Xml) "song_next")
        Test-Tapped "tapped-choice" "Play next, for a song," { Send-Tap $box "any" 0.3 }
    }
    Try-One "under-way" {
        Tell "pace 3000"
        Search-Songs "kind_songs" "blue"
        $song = Get-Song
        $before = @(Get-Said).Count
        Send-Tap $song.Box "any" 0.1
        if (-not (Wait-Said $before "^\s*Play \d+:" 5)) { throw "the song that was tapped was not begun" }
        $from = @(Get-Said).Count
        # A real helper finishes a choice before it says goodbye, and one that macOS does not wait for says none. So a choice is left half way
        # only by a helper that falls.
        Tell "falls $Away"
        $took = Wait-Back $from
        $told = Get-Told (Get-Xml 2)
        Start-Sleep -Seconds 6
        $again = @(Get-Said | Select-Object -Skip $from | Where-Object { $_ -match "^\s*Play \d+:" })
        Tell "pace 900", "pause"
        if ($again) { Add-Result "under-way" "FAIL" "a song was begun as the helper fell, and the new one was asked for it again" }
        else { Add-Result "under-way" "PASS" "a song was begun as the helper fell, and the new one was not asked for it again$told" }
    }
    $now = Get-AppProcess
    if ($now -ne $state.process) { Add-Result "process" "FAIL" "the app is not the process that it was at the start" }
} catch {
    $state.stopped = $_.Exception.Message
    Add-Result "run" "STOP" $state.stopped
} finally {
    if ($began) {
        $faults = Measure-Faults
        if (Wanted "crashes") {
            if ($faults) { Add-Result "crashes" "FAIL" "Android has noted $(Get-Count $faults 'fault or hang') of the app" }
            else { Add-Result "crashes" "PASS" "Android has noted neither a fault nor a hang of the app. The helper was put there anew $($state.times) times, and the app was back $($state.slowest) ms after it at the latest" }
        }
    }
    Tell "pace 900", "lyrics prompt", "pause"
    [pscustomobject]@{ seconds = [int]((Get-Date) - $started).TotalSeconds; swaps = $state.times; slowest = $state.slowest; stopped = $state.stopped; checks = $script:results.ToArray() } | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $Out "results.json")
}
$passed = @($script:results | Where-Object { $_.Result -eq "PASS" }).Count
$skipped = @($script:results | Where-Object { $_.Result -eq "SKIP" }).Count
Write-Host ("{0} of {1} checks passed in {2} s{3}. The results are in {4}" -f $passed, $script:results.Count, [int]((Get-Date) - $started).TotalSeconds, $(if ($skipped) { ", and $skipped had nothing to look at" }), $Out)
if ($passed + $skipped -lt $script:results.Count) { exit 1 }
