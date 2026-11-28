# navigation

The app's routes and the tab shell. They compose the screens of every feature,
so they sit above `lib/features/` (and `lib/core/` never depends on them):
`lib/app.dart` uses this folder, this folder uses the features'
`presentation/` layers. See `docs/adr/0008-navigation-and-generated-code.md`.
