# Aletheia

The iOS app target. SwiftUI and UIKit, with GRDB on SQLite for storage.

| Folder | Contents |
| --- | --- |
| `Main.swift` | App entry point and global setup |
| `Composition/` | The compositor that builds and wires the app's services at launch |
| `Screens/` | One folder per screen: Home, Library, Search, Sources, Details, Reader, Activity, Settings and more |
| `Components/` | Views shared across screens |
| `Reader/` | Reader engine and its contract with the reader screen |
| `Network/` | Networking, source and tracker clients |
| `Providers/` | Tracker integrations: AniList, MyAnimeList, MangaBaka |
| `Recommendations/` | On-device recommendation models (v3, v4) |
| `Translate/` | Text detection and translation engines |
| `Database/` | GRDB client, migrations, records and views |
| `Models/` | Domain models, enums and smart-collection rules |
| `Environment/` | Preferences, routing, theme and layout values |
| `Constants/` | App-wide constants |
| `Keychain/` | Keychain storage for credentials |
| `Demo/` | Debug-only demo data used by the `Demos` target |
| `Extensions/`, `Utilities/` | Small helpers |
| `Resources/` | Assets, app icon and the string catalogue |
