# JSON String Converter – Nextpad++ plugin (macOS)

Turns an escaped JSON string into real, formatted JSON.

This is the macOS port of the
[JSON String Converter](https://github.com/meysam-mahdavirad/JsonStringConverter)
Notepad++ plugin by Meysam Mahdavirad. The JSON engine (`src/JsonCore.cpp`) is
the upstream code, unmodified; only the plugin shell is rewritten for the
Nextpad++ macOS plugin interface.

Before:
```
"{\"name\":\"John\",\"tags\":[\"a\",\"b\"],\"address\":{\"city\":\"Paris\"}}"
```
After (Plugins → JSON String Converter → JSON string -> JSON (formatted)):
```json
{
    "name": "John",
    "tags": [
        "a",
        "b"
    ],
    "address": {
        "city": "Paris"
    }
}
```

## Menu commands
| Command | What it does |
|---|---|
| JSON string -> JSON (formatted) | Unescapes and pretty-prints |
| JSON string -> JSON (unescape only) | Unescapes and leaves the layout as is |
| Pretty print JSON | Formats JSON with 4-space indentation |
| Minify JSON | Removes all whitespace |
| JSON -> JSON string (escape) | The reverse: turns JSON into an escaped string |

* Works on the selection, or the whole document when nothing is selected.
* Surrounding quotes are optional (`{\"a\":1}` works too).
* Double- or triple-escaped strings are unwrapped completely.
* `\uXXXX` escapes become real characters in UTF-8 documents.
* If the result isn't valid JSON, you get a message with line/column.
* Every change is one Undo step (Cmd+Z).
* Nextpad++ ignores shortcuts proposed by plugins, so assign your own under
  **Edit → Shortcut Mapper… → Plugin commands** (the Windows original uses
  Ctrl+Alt+Shift+J).

## Install

**From Plugins Admin.** JSON String Converter is in the Nextpad++ plugin
store: **Plugins → Plugins Admin**.

**By hand.** Unzip the release archive, move the `JsonStringConverter` folder
into `~/Library/Application Support/Nextpad++/plugins/`, and restart
Nextpad++.

## Build from source

Needs the Xcode command line tools and CMake 3.20 or later. The build uses no
network.

```sh
cmake -S . -B build
cmake --build build
```

That produces `build/JsonStringConverter.dylib`: universal (Apple Silicon and
Intel), macOS 11 or later, with the version recorded in the file.

```sh
ctest --test-dir build    # core tests, no host needed
cmake --install build     # copy into the Nextpad++ plugins folder; quit Nextpad++ first
```

## License

MIT – see [LICENSE](LICENSE) (the upstream plugin's license).
`vendor/NppPluginInterfaceMac.h` is the plugin interface header of
[Nextpad++](https://github.com/nextpad-plus-plus/nextpad-plus-plus-macos),
GPL-3.0.
