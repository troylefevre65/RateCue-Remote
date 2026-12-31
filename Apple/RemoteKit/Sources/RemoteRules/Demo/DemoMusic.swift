// SPDX-License-Identifier: GPL-3.0-only

/// The music of the demo. All of it is made up: no album, no artist and no title here is anybody's. It is what the pictures of the apps have as
/// well, from `Android/pictures/music.json`, and a test says when the two are no longer the same.
enum DemoMusic {
    struct Track { let title: String, seconds: Double }
    struct Album { let title: String, artist: String, cover: String, genre: String, year: Int, rateHz: Int, bitDepth: Int, tracks: [Track] }
    struct Playlist { let title: String, tracks: [String] }
    /// An album, or with `plays` a station that begins with a track of that album's.
    struct Pick { var album: String?, station: String?, plays: String? }
    struct Shelf { let title: String, reason: String?, picks: [Pick] }

    static let albums: [Album] = [
        Album(title: "Tidewater", artist: "The Harbor Trio", cover: "tidewater", genre: "Jazz", year: 2023, rateHz: 96_000, bitDepth: 24, tracks: [
            Track(title: "Low Lamps", seconds: 252),
            Track(title: "First Light", seconds: 331),
            Track(title: "The Long Pier", seconds: 388),
            Track(title: "Tidewater", seconds: 423),
            Track(title: "Evening Rain", seconds: 371),
            Track(title: "Slack Water", seconds: 227)
        ]),
        Album(title: "Night Crossing", artist: "Ada Quill", cover: "night-crossing", genre: "Folk", year: 2025, rateHz: 192_000, bitDepth: 24, tracks: [
            Track(title: "Ferry Song", seconds: 204),
            Track(title: "Paper Stars", seconds: 241),
            Track(title: "Night Crossing", seconds: 276),
            Track(title: "Light on the Water", seconds: 219),
            Track(title: "Kettle Song", seconds: 187),
            Track(title: "Rain at the Window", seconds: 214)
        ]),
        Album(title: "Signal Fires", artist: "The Tin Lanterns", cover: "signal-fires", genre: "Rock", year: 2019, rateHz: 44_100, bitDepth: 16, tracks: [
            Track(title: "Rude Awakening", seconds: 203),
            Track(title: "Signal Fires", seconds: 238),
            Track(title: "Lightning Rod", seconds: 192),
            Track(title: "No Manners", seconds: 241),
            Track(title: "Last Orders", seconds: 176)
        ]),
        Album(title: "Field Notes for Piano", artist: "Elin Marsh", cover: "field-notes", genre: "Classical", year: 2022, rateHz: 96_000, bitDepth: 24, tracks: [
            Track(title: "Aubade", seconds: 182),
            Track(title: "Study in Half-Light", seconds: 264),
            Track(title: "Reverie", seconds: 305),
            Track(title: "Waltz for a Rainy Sunday", seconds: 221),
            Track(title: "Nocturne", seconds: 346)
        ]),
        Album(title: "Glasshouse", artist: "Quay Lane Players", cover: "glasshouse", genre: "Electronic", year: 2024, rateHz: 48_000, bitDepth: 24, tracks: [
            Track(title: "Condensation", seconds: 312),
            Track(title: "Light Through Glass", seconds: 287),
            Track(title: "Fernery", seconds: 254),
            Track(title: "Rain on the Roof", seconds: 330)
        ]),
        Album(title: "Copper & Rye", artist: "Marlow Street Band", cover: "copper-and-rye", genre: "Soul", year: 1976, rateHz: 44_100, bitDepth: 24, tracks: [
            Track(title: "Copper & Rye", seconds: 233),
            Track(title: "Lamplight Shuffle", seconds: 198),
            Track(title: "Slow Tide", seconds: 264),
            Track(title: "Market Day", seconds: 182),
            Track(title: "Last Bus Home", seconds: 245)
        ]),
        Album(title: "Northbound", artist: "The Paper Planets", cover: "northbound", genre: "Electronic", year: 2021, rateHz: 48_000, bitDepth: 24, tracks: [
            Track(title: "Northbound", seconds: 258),
            Track(title: "Taillights", seconds: 226),
            Track(title: "Ring Road in the Rain", seconds: 244),
            Track(title: "Night Bus", seconds: 271),
            Track(title: "Small Hours", seconds: 301)
        ]),
        Album(title: "Winter Quarters", artist: "Orrin Vale", cover: "winter-quarters", genre: "Ambient", year: 2020, rateHz: 96_000, bitDepth: 24, tracks: [
            Track(title: "First Snow", seconds: 274),
            Track(title: "The Lighthouse in March", seconds: 318),
            Track(title: "Woodsmoke", seconds: 247),
            Track(title: "Long Nights", seconds: 352),
            Track(title: "Rain Before Dawn", seconds: 289)
        ])
    ]

    static let playlists: [Playlist] = [
        Playlist(title: "Late, with the Lamps Low", tracks: [
            "First Light", "Paper Stars", "Fernery", "Small Hours", "Reverie",
            "Slow Tide", "Woodsmoke", "Evening Rain", "Night Crossing", "Nocturne"
        ]),
        Playlist(title: "Sunday Kitchen", tracks: [
            "Market Day", "Kettle Song", "Aubade", "Lamplight Shuffle", "Low Lamps",
            "Waltz for a Rainy Sunday"
        ]),
        Playlist(title: "The Long Way Home", tracks: [
            "Northbound", "Taillights", "Signal Fires", "Last Bus Home", "Night Bus",
            "Ferry Song", "The Long Pier"
        ])
    ]

    static let home: [Shelf] = [
        Shelf(title: "Picked for You", reason: nil, picks: [
            Pick(album: "Tidewater"),
            Pick(station: "The Harbor Trio and Others", plays: "Tidewater"),
            Pick(album: "Winter Quarters")
        ]),
        Shelf(title: "Played Lately", reason: nil, picks: [
            Pick(album: "Night Crossing"),
            Pick(album: "Copper & Rye"),
            Pick(album: "Field Notes for Piano")
        ]),
        Shelf(title: "More Like Northbound", reason: "Because you played Northbound", picks: [
            Pick(album: "Glasshouse"),
            Pick(station: "The Tin Lanterns and Others", plays: "Signal Fires")
        ])
    ]
}
