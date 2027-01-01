# A Mac as an Apple Music streaming appliance

**For whoever wants a Mac that does one thing:** it stands by the hi-fi with no display, plays Apple Music to a DAC, and is controlled from a phone or a tablet. This page has the settings I recommend for that Mac. It should start by itself, stay awake, keep quiet, and need nobody at it.

> **These settings trade security for convenience.** The Mac logs in by itself, and its disk opens without your password. Whoever can touch it, or carries it away, has what is in its account. Use them only for a Mac that has **no other job**, and keep nothing private on it. **Your Apple Account is the most private thing that can be there:** sign in to Music, and keep iCloud off this Mac. On a Mac that you also work with, leave FileVault on and log in by hand: [the helper's guide](INSTALL.md#a-mac-without-a-display) has that way.

This is my recommendation and no test report. I have tried RateCue and the remote on one Mac with one DAC, with macOS 27.3 and 27.3.1. The names of the settings follow Apple's guides for macOS 27, and I have not compared each with the screen. Another macOS may name them differently. Where I have seen something work, the page says so with a date. The rest is Apple's description of a setting, or my reason for it.

## The list

Do these at the Mac, with a display or over Screen Sharing. All but the last two groups are in **System Settings**.

### It starts by itself

| Setting | Set it to | Why |
| --- | --- | --- |
| **Privacy & Security → FileVault** | Off, **before the next one** | You cannot have both. While FileVault is on, macOS wants a login by hand, and [the setting for automatic login is dimmed](https://support.apple.com/en-us/102316). |
| **Users & Groups → Automatically log in as** | The account that plays the music | Music, RateCue and the helper run in that account. Until it is logged in, no remote reaches the Mac. |
| **Energy → Start up automatically after a power failure** | On | The Mac comes back after a power cut. Some Macs have **Start up when power is connected** instead: choose [**After power failure**](https://support.apple.com/guide/mac-help/mchlp1168/mac). |
| **General → Login Items & Extensions → Open at Login** | Add Music | Music can take a minute or more to start, so let it do that before you pick up the remote. |
| **Privacy & Security → Advanced → Log out automatically after inactivity** | Off | A logged-out Mac plays nothing. |

### It stays awake

| Setting | Set it to | Why |
| --- | --- | --- |
| **Energy → Prevent automatic sleeping when the display is off** | On | This one matters most. Music keeps the Mac awake only while it plays, and a Mac that sleeps may not answer the remote. |
| **Energy → Wake for network access** | On | A second line of defence, should it sleep all the same. |
| **Lock Screen → Start Screen Saver when inactive** | Never | Nobody is there to see it. |
| **Lock Screen → Turn display off when inactive** | **Never,** with helper 0.4.2 | Play Next fails there while the display is asleep. The next helper turns the display on by itself, and then any time will do: the display may sleep, the Mac may not. With a helper older than 0.4.2, play made no sound either while the screen was off. |
| **Lock Screen → Require password after screen saver begins or display is turned off** | Never | So that no locked screen is in the way of Play Next, which goes by Music's window. I have not tried it with a locked screen. |

On a MacBook, look under [**Battery**](https://support.apple.com/guide/mac-help/change-battery-settings-mchlfc3b7879/mac), **Additional Options**, for **Prevent automatic sleeping on power adapter when the display is off**. Keep it on its power adapter, with the lid open. Apple's page for it names no start after a power failure.

### It keeps quiet

| Setting | Set it to | Why |
| --- | --- | --- |
| **Focus → Share across devices** | Off, **before the next one** | This matters only if the Mac is signed in to iCloud after all. Your phone could then go silent together with it. |
| **Focus → Do Not Disturb** | On, with no end if macOS offers that | No notifications. Allow no people and no apps in it. Apple's guide shows only times that end: a [schedule](https://support.apple.com/guide/mac-help/mchl613dc43f/mac) for every day is the other way. |
| **Sound → Play sound effects through** | The Mac's own speakers, not the DAC | Do Not Disturb does not stop every alert sound. RateCue's **Keep Alerts Off the Output Device** does this for you, and is on from the start. |
| **Sound → Play sound on startup** and **Play user interface sound effects** | Off | The Mac has nothing to say. |

### It restarts only when you say so

| Setting | Set it to | Why |
| --- | --- | --- |
| **General → Software Update → Automatic updates**, the ⓘ: **Install macOS updates** | Off | An update restarts the Mac, perhaps in the middle of an album. RateCue also reads Music's log, and a new macOS can change what is in it. |
| In the same place: **Download new updates when available**, and [**Install Security Responses and system files**](https://support.apple.com/guide/mac-help/mchla7037245/mac) | On | They close holes. One of them may still ask for a restart. **Background Security Improvements** is a setting of its own, under [**Privacy & Security**](https://support.apple.com/guide/mac-help/mchl211c911f/mac): leave it on too. |

**Then install macOS updates yourself,** soon after they come out. A Mac that logs in by itself should not also be out of date.

### You can reach it

| Setting | Set it to | Why |
| --- | --- | --- |
| **General → Sharing → Screen Sharing** | On. **Allow access for:** **Only these users**, and there the account that plays the music | It is how you see the Mac's screen with no display. The account's long password guards it. You need Screen Sharing later too: pairing another phone takes the code from the Mac's screen. |
| Every other switch under **General → Sharing** | Off | File Sharing, Remote Login and Remote Management among them. The remote needs none of them. |
| **Network → Firewall** | On | The helper works with it. macOS asks once whether the helper may accept connections. |
| The network | A cable, if you can | One thing less to fail. A reserved address in your router makes the Mac easier to find for Screen Sharing. |

**Open nothing to the Internet.** Forward no port of your router to this Mac, neither Screen Sharing nor the helper's 47826. All of this is for your home network.

### Music plays it as it is

In Music, under **Music → Settings → Playback** ([Apple's page](https://support.apple.com/guide/music/playback-settings-musdf855a1b/mac)):

| Setting | Set it to | Why |
| --- | --- | --- |
| **Lossless audio** | On | Without it every track of Apple Music is a lossy stream. |
| **Streaming**, and **Download** | **High Resolution Lossless** | You get the best that Apple has of each track. Choose **Lossless** if your DAC ends at 48 kHz. |
| **Dolby Atmos** | Off | The Atmos mix is a lossy stream, and Music plays it in place of the lossless one. |
| **Song Transitions** | Off, if your Music lets you turn it off | AutoMix, which Apple names as the default, and Crossfade blend one song into the next. Apple's guide names only these two. |
| **Sound Check** and **Sound Enhancer** | Off | Both change the sound. Music still evens out the tracks of a station, and I know of no setting that stops it. |
| **Window → Equalizer** | Off | For the same reason. |
| Music's own volume slider | Full | Below full, Music makes every sample smaller. **Pause the music and turn your amplifier down first.** If nothing after the Mac has a volume control, leave the slider where the music is comfortable. |
| The Mac's own volume, in **System Settings → Sound** | Full, if macOS lets you set it for your DAC | The same reason, and the same warning. With many DACs it cannot be set. |

### The DAC follows the music

In [RateCue](https://github.com/troylefevre65/RateCue#get-the-preview)'s menu:

| Setting | Set it to | Why |
| --- | --- | --- |
| **Monitor Apple Music** | On | RateCue then shows each track's format, and so does the remote. |
| **Launch at Login** | On | It is back after a restart. |
| **Select Output Device** | Your DAC | |
| **MIDI Setup Switcher (Beta)** | On, once you have tried it at the Mac | It sets the DAC to each track's sample rate and bit depth. It is off until you turn it on, works with a DAC on USB or Thunderbolt, and has been tried with one DAC. Play a few albums of different formats while you still see the menu. |

Choose the DAC as the Mac's output under **Sound** as well, and leave it switched on. If a DAC disappears, macOS plays through something else.

## Two that are yours to choose

| | What it gives | What it costs |
| --- | --- | --- |
| [**General → AirDrop & Continuity → AirPlay Receiver**](https://support.apple.com/guide/mac-help/stream-video-and-audio-with-airplay-mchld7e543a0/mac) | The hi-fi is a speaker for your phone too | It is one more service on the network, and somebody else's phone can play into the hi-fi. So require a password |
| [**Siri**](https://support.apple.com/guide/mac-help/turn-on-and-activate-siri-mchlb66b4ad6/mac), on a Mac with a microphone | You ask for music by voice | A microphone listens in the room, and Siri's answer comes through the hi-fi |

**Want neither? Turn both off.** While their sound plays, Music is not alone on the DAC, and by its rule RateCue does not switch then. It should go on with the next track. I have tried neither of them on such a Mac, nor how much of them works with iCloud off.

## The account

- **Make one for the music alone,** and sign in to Music there, in Music itself. Then look at the top of **System Settings**: if the Mac has signed in to iCloud as well, sign out of it there. A Mac that is signed in to iCloud is a trusted device: it [can show a verification code](https://support.apple.com/guide/mac-help/factor-authentication-appleaccount-mchl8bd4e9c2/mac) for your Apple Account, and on this Mac whoever stands at it could ask for one. **What that costs:** Find My does not know this Mac, so it cannot help you look for it. Whether macOS keeps the two apart I have not tried, and Apple's pages do not say. Leave mail, messages, photos, files and saved passwords out of it. That is what makes the trade at the top of this page a fair one.
- **Music that is signed in can buy.** Apple has [a setting that asks for the password at every purchase](https://support.apple.com/en-us/119848). I have not looked at where it stands on a Mac with iCloud off.
- **Do not log in to the Mac with an Apple Account password.** macOS [does not log in by itself](https://support.apple.com/en-us/102316) to such an account. Give it a password of its own, and a long one: 20 characters or more. You seldom type it, since the Mac logs in by itself. It guards the Mac against others on your network, through Screen Sharing. It does not guard it against somebody who stands at it.
- **Make it a standard account,** and keep an administrator's beside it that does not log in by itself. RateCue then needs [its log helper](https://github.com/troylefevre65/RateCue/blob/main/INSTALL.md#the-log-helper-for-an-account-that-is-not-an-administrator), and macOS asks for an administrator now and then while you set things up. Keep that name and password at hand for later as well: some updates of RateCue want the log helper installed once more.

## In which order

1. The account and **System Settings**, as above.
2. **Turn your amplifier down.** Then Music: sign in, set **Playback** and the volume, and play something.
3. RateCue, and its four settings.
4. [The helper](INSTALL.md#the-short-way), at the Mac's screen, since macOS asks its questions there. Give it [the permission for Play Next](INSTALL.md#musics-window-for-play-next) too.
5. [The app](Android/INSTALL.md) on your phone or tablet, and pair it.

## Try it before you take the display away

1. **Turn the amplifier down.** Restart the Mac and touch nothing.
2. **Wait three minutes,** then open the app and play something. On Dec 30, 2026, with no display connected, my remotes were back after 74 seconds, and Music answered after 1 minute 46.
3. **Look at the format** in the app or on the DAC. It should be the track's.
4. **Leave it alone for an hour** with nothing playing, then press play. This shows whether the Mac stays awake.
5. **Put a song next** with Screen Sharing closed. On Jan 1, 2027 it worked with the Mac's display on and nobody looking at it, and failed each time the display was asleep, with helper 0.4.2. With that helper, set **Turn display off when inactive** to **Never**. If it fails all the same, go through [the permission for Play Next](INSTALL.md#musics-window-for-play-next) once more. Everything else works without it.

To try the power cut, shut nothing down by pulling the plug: a disk can lose what it was writing. Check the setting instead. If the power fails often where you live, a small UPS is the better answer.

## What can still go wrong

- **The Internet goes away.** Streaming stops when Music has played what it holds. Songs you have downloaded in Music do not need it.
- **macOS asks something after an update,** and nobody is there to answer. If a remote stops working after an update, look at the Mac's screen first.
- **These are development previews.** [The notes for the first beta](BETA-NOTES.md) have what does not work yet.
