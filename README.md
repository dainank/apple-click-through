# Apple Click-Through

> [!CAUTION]
> This script is WIP. There may be unforeseen issues.

This script **enables click through on macOS**, allowing you to **click UI elements inside inactive windows without clicking the window first**.

> [!NOTE]
> Tested and working on MacOS 27 & 28. Prior versions may be compatible.

----

## Setup
> Can be done without cloning repo if desired.

1. `brew install hammerspoon`
    - If you are not using [Homebrew][2], simply install [Hammerspoon][3] from their website.
2. Launch `hammerspoon`.
2. Configure `hammerspoon` such that it has sufficient rights.
3. Click on the **hammer** icon in the top-right menu bar and select **Open Config**.
    - This config is located at `/Users/$USER/.hammerspoon/init.lua` for me.
4. Run [`./install.sh`](./install.sh) from the repository root to install the module files into `~/.hammerspoon/clickthrough` and patch your existing `~/.hammerspoon/init.lua` safely.
5. Click on the **hammer** icon again and press **Reload Config**.
6. `tail -f ~/Library/Logs/apple-click-through/main.log`
    - This prints click event logs to verify the solution and debug unexpected behavior.

----

## Update
> Repeat step 4 from above.

Pull the latest changes from this repository and run `./install.sh --force` to refresh the module files and reapply the loader line in your `~/.hammerspoon/init.lua`.

> [!TIP]
> The above requires quite some manual work, it is easier to clone the repository. For updates, you can then just run `git pull && ./install.sh --force` to get latest changes. Feel free to automate this one-liner every month or so for automatic latest greatest.

----

## To Note

- If you encounter any issues or have improvements in mind, please let me know via the [issues tab](https://github.com/dainank/apple-click-through/issues)! Include a relevant log snippet (see step 6 above for info).
- For any applications that misbehave with this script, you can exclude them by adding their app name or bundle ID to `EXCLUDED_APPS` at the top of `clickthrough/event.lua` (find the bundle ID with `osascript -e 'id of app "AppName"'`), then reload the Hammerspoon config.
- Logging is enabled by default; to disable it, add `hs.settings.set("apple-click-through.logging.enabled", false)` before loading Click Through in your Hammerspoon `init.lua`.

  [1]: https://github.com/dainank/apple-click-through/blob/main/init.lua
  [2]: https://brew.sh/
  [3]: https://www.hammerspoon.org/

----

## History

The original [GitHub Gist for this idea, can be found here](https://gist.github.com/dainank/fd236aa71a8b3fcf637b9d8428ce98db), which was sparked by this discussion [here](https://apple.stackexchange.com/q/269622/583325).

----

## Special Thanks
> ... to all the people submitting issues and testing this script!

- [@ojde](https://github.com/ojde)
- [@autoclave73](https://github.com/autoclave73)
