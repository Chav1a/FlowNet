# Phone page generator (fork)

The Built-in Usenet phone page (`tvosApp/NuvioTV/Sources/Core/Usenet/BuiltIn/BuiltInUsenetPhonePageHTML.swift`)
is official NuvioTV's page, built from its own templates and English strings:

1. Download NuvioTV `dev` to a folder (it needs `app/src/main/java/com/nuvio/tv/core/server/Usenet*WebPage.kt`
   and `app/src/main/res/values/*.xml`).
2. `pwsh gen-page.ps1 -Ref <that folder> -Out official.html`
3. `pwsh fork-page.ps1 -In official.html -Out fork.html` applies the fork's edits:
   - The Providers tab is removed, because NuvioTVOS manages NNTP servers itself.
   - Indexers get Enabled and Delete.
   - A Search results panel is added for the global options (`fork-search-panel.html`, `fork-search-script.js`).
4. Wrap `fork.html` in the Swift file's `#"""` literal.

The page talks to `BuiltInUsenetPhoneAPI.swift`, which implements official NuvioTV's phone API.
