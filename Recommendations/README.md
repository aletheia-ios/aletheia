# Recommendations

Background Assets extension. iOS runs it to download recommendation models while the app is
not open, so a model chosen in Settings is ready the next time it launches.

`BackgroundDownloadHandler.swift` decides which asset packs to download. The models
themselves are used by `Aletheia/Recommendations/`.

This target shares the App Group `group.moe.aletheia` with the app.
