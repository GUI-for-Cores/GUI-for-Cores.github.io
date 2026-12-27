# Updates

## Update the desktop app

Open **Settings → About** and click the version number to check for updates. Once the download finishes, click **Restart APP**. On Windows, macOS and Linux, the updater replaces the application and clears the previous rolling release.

## Upgrade from 1.x to 2.0

Both 2.0 desktop apps use Wails v3. Install the full desktop update when moving from 1.x. Rolling releases built for 1.x are incompatible with the desktop APIs in 2.0.

If you replace the app manually, quit it completely and move the `rolling-release` folder out of your [data directory](./01-install.md#_5-directory-dissection) before opening the new version. Keep your subscriptions, profiles and plugins in place. The same steps restore the bundled interface if the window goes blank after an upgrade.

## Rolling releases

A rolling release updates only the frontend and usually requires a smaller download. Changes to native features or Go services require a full desktop update.

1. Turn on **Enable Rolling Release** under **Settings → Advanced** and restart the app.
2. Install the **滚动发行** plugin from the Plugin Hub.
3. Use the plugin to download a frontend compatible with your desktop version.

Development builds of 2.0 with `dev` in the version always load the bundled interface, even when rolling releases are enabled.
