# What a remote is told while RateCue runs against made-up devices

RateCue has a test that runs its switcher against made-up output devices and a made-up Music: [a made-up device](https://github.com/troylefevre65/RateCue/blob/main/DEVELOPER-ENGINEER.md#a-made-up-device) in its engineer's guide. This folder has what a remote is told in those cases, with what is so beside it. An app's tests can read it, and hold what the app shows against what is so.

`ratecue-states.jsonl` has one JSON object on a line:

| Field | What it is |
| --- | --- |
| `name` | The case: its seed, its made-up device, and which change of streams in it |
| `event` | The `state` that the helper sends then. The helper's own code made it, from what RateCue showed |
| `isSo` | The stream that is heard, as `rateHz` and `bitDepth`, and what the device chosen in RateCue is at, as `deviceRateHz` and `deviceBitDepth`. Without a `bitDepth` the stream is not lossless |

What RateCue calls confirmed is what is heard, in every line. Where the device gives RateCue no format, or no depth, `event` has none either, and `isSo` still says what the device is at.

The devices, the tracks and the times are made up. A line says nothing of a real DAC, of USB, or of what is heard.

## To make it anew

In a clone of RateCue, and then in this repository's `Helper`:

```sh
sh Scripts/virtual-dac.sh 2000 1
REPLAY_IN=<clone of RateCue>/.build/virtual-dac/report-states.jsonl REPLAY_OUT="$PWD/../Protocol/replay/ratecue-states.jsonl" \
    swift test --filter ReplayLinesTests
```

The sweep has thousands of lines that say the same, and one stays for each different thing that is shown. These 207 are from RateCue at `cadc524` and the helper at `d9a70cc`.
