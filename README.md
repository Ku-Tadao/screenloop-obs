# screenloop-obs

The OBS build that [ScreenLoop](https://github.com/Ku-Tadao/ScreenLoop) downloads on first start.

It is official [OBS Studio](https://github.com/obsproject/obs-studio) without the user interface,
with one patch file per OBS version (`33.0.3.patch`). The patch:

- raises the audio track limit from 6 to 24, so ScreenLoop can record every app on its own track
  (`MAX_AUDIO_MIXES`, `MAX_OUTPUT_AUDIO_ENCODERS`, and the default track mask of a new source);
- adds a `process_id` setting to the application audio capture source, so ScreenLoop can record an
  app whose sound plays in a process without a window (a WebView2 app plays from a hidden
  grandchild process that capturing the app's window does not include);
- saves CPU while recording: the graphics thread sleeps until just before the next frame instead of
  spinning, and the AAC encoder repeats its last packet for a track that stays silent, which is most of
  the 24;
- gets the picture back in well under a second after Windows briefly takes the screen away (an admin
  prompt, Ctrl+Alt+Del, a resolution change), where OBS waits three seconds;
- adds four `libobs` fixes by Segergren for encoder failures and graphics tasks during video resets;
- leaves out the plugins that need Qt, the browser, or capture card SDKs.

The package includes the Visual C++ runtime files OBS needs, so it does not depend on the version
installed in Windows.

The build reports its version as `<version>-screenloop`. ScreenLoop uses that label to know the
24-track limit is available.

## Files

- `versions.json`: the catalog ScreenLoop reads. One entry per OBS version: download link and SHA-256.
- `build.ps1`: clones OBS at the version tag, applies the patch, builds, and packs `OBS-<version>.zip`.
- `.github/workflows/build.yml`: runs `build.ps1`, publishes the zip as a release, and updates `versions.json`.

## Adding an OBS version

1. Check out the new OBS tag, apply the previous patch (`git apply --3way`), fix what no longer applies,
   and save `git diff <tag>` as `<version>.patch`.
2. Run the **Build OBS** workflow with that version.

Building locally needs Visual Studio 2022 or newer with the MSVC 14.44 toolset and its ATL component:

```powershell
./build.ps1 -Version 33.0.3
```

## License

OBS Studio is GPL-2.0-or-later (see `LICENSE`). The patch files are the complete source changes for
the released binaries; the rest of the source is the matching `obsproject/obs-studio` tag.
