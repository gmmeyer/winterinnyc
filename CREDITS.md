# Credits

The city is built from open data. The game must keep showing the credit
lines below wherever a license asks for one (the aerial photos do).

## City data

- **Aerial photos:** NYC 2024 orthoimagery (6-inch, flown March 2024), by
  the NYC Office of Technology and Innovation and the New York State
  Statewide Digital Orthoimagery Program. License: CC BY 4.0, per the
  city's metadata
  (https://github.com/CityOfNewYork/nyc-geo-metadata/blob/master/Metadata/Metadata_AerialImagery.md).
  Credited in the game's HUD.
- **Building shapes:** NYC 3-D Building Model (LoD2 CityGML), NYC Office of
  Technology and Innovation, via NYC Open Data (tnru-abg2).
- **Building types, wall materials, stoops and churches:** the Department
  of City Planning's Primary Land Use Tax Lot Output (PLUTO, 64uk-42ks:
  building class, floors, year built, historic districts, landmarks), joined
  to the footprints by tax lot (5zhs-2jue), via NYC Open Data.
- **Building footprints and heights, borough outlines, parks, roadbed,
  hydrography, piers (and the ferry slips' fender racks and the marinas'
  docks) and bridge structures:** NYC Open Data (datasets 5zhs-2jue,
  gthc-hcne, enfh-gkve, i36f-5ih7, pjs3-c3z5, 6hbv-tek4, r9cu-9r7b). The
  boats moored in Brooklyn Bridge Park's marina are where the aerial photos
  (above) show them.
- **Street trees, street centerlines and land cover:** NYC Parks Forestry
  Tree Points (hn5i-inap), the Citywide Street Centerline (CSCL, inkn-q76z)
  and the 2017 LiDAR land cover map (he6d-2qns), via NYC Open Data.
- **Street furniture:** NYC Open Data: hydrants (5bgh-vtsn), bus stop
  shelters (t4f2-8md7), LinkNYC kiosks (s4kf-3yrf), seating locations
  (esmy-s8q5), bicycle parking (592z-n7dk), DSNY litter baskets
  (8znf-7b2c), parking meters (693u-uax6) and newsstands (w9zq-xm8b); MTA
  subway entrances and exits (data.ny.gov, i9wp-a4ja).
- **Bridge tower positions and some towers' massing** (placement and setback
  heights for towers newer than the city's 3-D model): © OpenStreetMap
  contributors (ODbL), https://www.openstreetmap.org/copyright.
- **Address search** (the options menu's Go to box, looked up while
  playing): NYC Planning Labs GeoSearch (https://geosearch.planninglabs.nyc,
  from the city's Property Address Directory), and for ZIP codes
  OpenStreetMap's Nominatim (data © OpenStreetMap contributors, ODbL).
- **Ground elevation:** USGS 3D Elevation Program, 1/3 arc-second DEM
  (public domain, U.S. Government work).
- **Heights of raised and sunken roads:** the 2017 New York City
  topobathymetric lidar survey (public domain), via NOAA's Office for
  Coastal Management Digital Coast (Entwine point tiles on AWS Open Data,
  noaa-nos-coastal-lidar-pds, dataset 9306).
- **Planted medians, other parks and special pavements:** NYC Open Data:
  Planimetric Database medians (ees7-4ufv) and other open space
  (b7j8-z8a7: cemeteries, recreation areas), NYC Parks Greenstreets
  (mk9u-qu7i), NYC DOT pedestrian plazas (k5k6-6jex), and the Department
  of City Planning's Publicly Owned Waterfront (jr73-mxkz: the city's,
  state's and federal parks on the water, among them the National Park
  Service's Statue of Liberty, Ellis Island and Governors Island national
  monuments and Gateway National Recreation Area, and New York State's
  parks); street names from the street centerline (inkn-q76z).
- **The winter game's folding map** (`web/host/map/`, made by
  `tools/winter/make_map.py`): drawn from the city tiles above (streets,
  parks, water, bridges, bike docks); its pictures and lettering are its own.
- **The Unisphere's continents:** Natural Earth 1:110m land (public
  domain, naturalearthdata.com), reduced to 7.5-degree cells in
  `tools/citygen/landmarks.py`.
- **Elevated railways and walkways on decks:** NYC Open Data: Planimetric
  Database railroad lines (anc7-97cy: elevated, embankment, open-cut and
  at-grade track centerlines, named by line), railroad structures
  (dwer-xbgx: elevated stations) and sidewalks (52n9-sdep: the walkways on
  bridges and raised streets); the rail bridge and railroad viaduct
  outlines are in the bridge structures above (r9cu-9r7b). The stairs up
  to the elevated stations: the MTA's subway entrances and exits
  (data.ny.gov, i9wp-a4ja: each entrance's station) and subway stations
  (data.ny.gov, 39hk-dx4f: which stations are elevated).
- **Shop signs, sidewalk sheds and bike docks:** which buildings have shops
  and offices from PLUTO (above); sidewalk sheds from the Department of
  Buildings' permits, NYC Open Data (DOB NOW: Build, Approved Permits,
  rbx6-tga4: sidewalk shed permits issued and not expired on the day of the
  download); the bike share's docking stations (positions and sizes) from
  Citi Bike's public GBFS feed (https://gbfs.citibikenyc.com/gbfs/2.3/gbfs.json),
  used under Lyft Bikes and Scooters' Bikeshare Data License Agreement
  (https://citibikenyc.com/data-sharing-policy), which allows the data inside
  a product, not as a dataset of its own, and not the system's names or
  marks: the game draws generic blue bikes and names nothing. Shop names are
  invented (`tools/citygen/sign_names.py`), drawn in Anton, Lilita One, Alfa
  Slab One and Pacifico (Google Fonts, SIL Open Font License 1.1; the game
  holds only a texture of the names, not the fonts).
- **Browser storefronts and LED displays** use invented names and artwork.
  `web/tools/facade_type.py` renders glyphs from [Overpass](https://github.com/google/fonts/blob/main/ofl/overpass/OFL.txt),
  [Anton](https://github.com/google/fonts/blob/main/ofl/anton/OFL.txt) and
  [Alfa Slab One](https://github.com/google/fonts/blob/main/ofl/alfaslabone/OFL.txt),
  each by its respective project authors under the SIL Open Font License
  1.1. Only the resulting image ships with the game.
- **Street name signs:** the streets' names from the city's street
  centerlines (CSCL, above), drawn in Overpass Bold (Google Fonts, SIL Open
  Font License 1.1; `tools/citygen/street_signs.py`: the game holds only a
  texture of its letters, not the font).

`tools/citygen/fetch_data.py` and `tools/citygen/aerial.py` list exactly
what is downloaded from where.

## Characters

- Mannequin and animations: "Universal Animation Library [Standard]" by
  Quaternius, CC0 1.0 (see `assets/characters/mannequin/CREDITS.txt`).

## Sounds

Every sound is either synthesized for the game or cut from recordings
dedicated to the public domain under Creative Commons 0 (CC0 1.0, which
asks for no credit; they're listed anyway). `tools/audio/build_sounds.py`
downloads them (checking each Freesound page says CC0), cuts, loops and
normalizes them into `assets/audio/`; `tools/winter/make_sounds.py`
synthesizes the winter needs (footsteps on snow and slush, the bicycle and
its bell, dock and kickstand, winter wind, falling-snow hush, the snowplough
and rink skates) with numpy; `scripts/audio/sound_bank.gd` says which file
is which sound.

- **Synthesized** (numpy): in `tools/winter/make_sounds.py`, the winter
  sounds listed above; in `tools/audio/build_sounds.py`, wind up high, and
  the trains on the els' rumble and squeal, the day, night, distant-city
  and Times Square traffic beds (no recorded crowd or conversation).
- **Kenney** (kenney.nl, CC0): "Impact Sounds" (soft landings), "RPG Audio"
  (cloth for jumps), "Interface Sounds" (the sound switch's click).
- **Freesound** (freesound.org, each CC0), by uploader:
  - Nature: craigsmith, "G54-04-Pier Lap" (438839, waves lapping).
  - Around the city: brunoboselli, "Distant Ambulance Siren" (469363) and
    TRP, "200829 Sirens, distant, ambulence, police, urban echoes roof"
    (568814), far sirens; horns from DuranBurrus, "Car Horn" (547667),
    Brett+Butter, "Car Horn Honk 01 - Single, Distant - EXT Day Brooklyn
    Street corner" (553150), DeVern, "Car Horn Honk" (349922), kyles,
    "truck real horn honk quick polite warning" (637923) and
    BiblicalBricksProductions, "Car honk" (196139); AndrewAlexander,
    "car_idle_ext_loop" (369054, passing cars' engines); qubodup, "Distant
    Dog Bark" (813116) and Sadiquecat, "Thuir Distant dog bark" (792440).
  - Water: Logicogonist, "splash 1b" (807962); qubodup, "Waboba Moon Ball
    Water Splash 9" (867464); craigsmith, "G54-26-Person Swimming" (438845).
- **Soundscape map** (`assets/audio/soundscape.png`, from the city's land
  cover map and the USGS elevation model above, by
  `tools/audio/soundscape_map.py`): where parks, water and built-up blocks
  are, for the ambience.

The web game plays AAC copies of these (`web/public/audio`, made by
`tools/winter/web_sounds.py`). Its quests' sounds (`market_*.m4a`, `snow_*.m4a`) are made
with numpy by `tools/winter/quest_sounds.py`; the music box plays "Silent
Night" (Franz Xaver Gruber, 1818, public domain) in our own arrangement.
The skating's (`skate_*.m4a`) are made by `tools/winter/skating_sounds.py`; the
rink's loudspeaker plays "The Blue Danube" (Johann Strauss II, 1866, public
domain), synthesized in our own arrangement.
The crowd, bells and switch of the tree lighting (`lighting_*.m4a`, except the
carol) are made with numpy by `tools/winter/lighting_sounds.py`.
The home tree's (`home_*.m4a`) are made by `tools/winter/home_sounds.py`; the
far bells on Christmas Eve ring "Adeste Fideles" (attributed to John Francis
Wade, about 1744, public domain), synthesized in our own arrangement. Its
trees, ornaments, rooms and words are our own. The apartment's radiator, kettle, tap,
paper and coat (`story_*.m4a`) are made by `tools/winter/story_sounds.py`.
The small quests' (`errand_*.m4a`, `snowman_*.m4a`, `sled_*.m4a`) are made with
numpy by `tools/winter/small_sounds.py`; the piano plays "Good King Wenceslas"
(the tune from Piae Cantiones, 1582, public domain) in our own arrangement.

The observation decks' (`deck_*.m4a`: the elevator, its doors and bell, a boat's
horn) are made with numpy by `tools/winter/deck_sounds.py`.

The album's, the store windows' and the photograph's (`album_*.m4a`,
`windows_*.m4a`, `photo_*.m4a`) are made with numpy by
`tools/winter/album_sounds.py`; the windows' organ tune is our own. The stamps,
the stores and their names, the moving scenes and the words are our own too.

### Carols (recordings)

Sung by the **Singing Sergeants of the United States Air Force Band**. They
are works of the U.S. government, so performance, recording and the band's
own arrangements are in the
[public domain](https://commons.wikimedia.org/wiki/Template:PD-USGov-Military-Air_Force)
in the United States (17 U.S.C. § 105); the Air Force offered them on its
[Public Domain Music](https://www.music.af.mil/Multimedia/AF-Recordings/Public-Domain-Music/)
page, and each file's own copyright tag says "Free". The carols themselves
are traditional or long out of copyright. Downloaded from Wikimedia Commons
on December 27, 2026; no endorsement by the Air Force is implied.

What we changed (`tools/winter/carol_sounds.py`, which checks the SHA-256 of
each original): cut to a verse, faded at the cuts, set to one loudness, mixed
to mono (the street singers and the carol at the tree), and re-encoded as AAC;
for the arch the recording is split into its middle and its sides, the latter
with some added echo.

- [Here We Come A'Wassailing](https://commons.wikimedia.org/wiki/File:Here_We_Come_A%27Wassailing_-_Singing_Sergeants_-_United_States_Air_Force_Band.mp3),
  a medley arranged by Michael Davis (CMSgt, USAF), from "Wintertime" (1999).
  Used: "Good Christian Men, Rejoice" (`choir_rejoice`; German, 14th century),
  "Bring a Torch, Jeanette, Isabella" (`choir_torch`; French, 1553), "In the
  Bleak Midwinter" (`choir_midwinter`; Christina Rossetti, 1872, and Gustav
  Holst, 1906), "How Great Our Joy" (`choir_sheep`; German, 1623), "Ding Dong
  Merrily on High" (`choir_bells`; Thoinot Arbeau, 1589, words by George
  Ratcliffe Woodward, 1924).
  [Original file](https://upload.wikimedia.org/wikipedia/commons/1/1e/Here_We_Come_A%27Wassailing_-_Singing_Sergeants_-_United_States_Air_Force_Band.mp3),
  SHA-256 `44713a68e283be4630b5470fde633f24c10713d095fe412280d309bfac955852`.
- [Deck the Halls](https://commons.wikimedia.org/wiki/File:Deck_the_Halls_-_Singing_Sergeants_-_United_States_Air_Force_Band.mp3)
  (`choir_deck`; Welsh, 16th century, words by Thomas Oliphant, 1862),
  arranged by Robert Thurston (USAF Band), from "Light One Candle" (2004).
  [Original file](https://upload.wikimedia.org/wikipedia/commons/8/8a/Deck_the_Halls_-_Singing_Sergeants_-_United_States_Air_Force_Band.mp3),
  SHA-256 `bfac337a85ba78268bd1a6f74035dc25c61a11fe70c3dac2cc96e6b0724a4680`.
- [Silent Night](https://commons.wikimedia.org/wiki/File:Silent_Night_%281990%29_-_Singing_Sergeants_-_United_States_Air_Force_Band.mp3)
  (`choir_few`, `choir_room`; Franz Xaver Gruber, 1818, words by Joseph Mohr,
  in English by John Freeman Young, 1859), from "Christmas in Washington"
  (1990).
  [Original file](https://upload.wikimedia.org/wikipedia/commons/b/b8/Silent_Night_%281990%29_-_Singing_Sergeants_-_United_States_Air_Force_Band.mp3),
  SHA-256 `0ee704a92f2c179923f7e68d29effe82c5f13a0ece4e5c42309d60b55e946c7b`.
- [Carols of the Season](https://commons.wikimedia.org/wiki/File:Carols_of_the_Season_-_Singing_Sergeants_-_United_States_Air_Force_Band.mp3),
  with the Concert Band, arranged by Keith Laurent and Robert Thurston, from
  "Christmas on Stage and Screen" (1996). Used: its end, "O Come, All Ye
  Faithful" (`lighting_song`; John Francis Wade, 1751, in English by Frederick
  Oakeley, 1841).
  [Original file](https://upload.wikimedia.org/wikipedia/commons/4/4a/Carols_of_the_Season_-_Singing_Sergeants_-_United_States_Air_Force_Band.mp3),
  SHA-256 `66d984e73bcf899e2410c733fa7ddbead791ad324b9ea40dde487bbb56af3470`.

## Reference photos

Not part of the game: free-licensed photos from Wikimedia Commons that
`tools/reference/compare.py` downloads (to `build/reference/photos/`, never
committed) to compare the game with reality (`docs/REFERENCE.md`). If any
are shown publicly, credit them as below and keep the share-alike terms.

- times_square: "Times Square looking south from 46th Street", Dough4872,
  CC BY-SA 4.0.
- fifth_ave_esb: "29th St 5th Av 03 - Marble Collegiate Church",
  Tdorante10, CC BY-SA 4.0.
- flatiron: "Flatiron Building - panoramio (5)", qwesy qwesy, CC BY 3.0.
- park_ave: "Park Ave - panoramio", Elvis Boaventura, CC BY 3.0.
- totr_south: "New York skyline from Top of the Rock", Hugo Maestá,
  CC BY-SA 4.0.
- totr_north: "Sunset at the Top of the Rock (north side)", Nicolas Lh.,
  CC BY-SA 2.0.
- brooklyn_bridge: "Brooklyn Bridge, New York City, 20231005 0939 2163",
  Jakub Hałun, CC BY-SA 4.0.
- dumbo: "Manhattan Bridge and Empire State Building from Washington
  Street, Dumbo, Brooklyn, New York", Christian David, CC BY-SA 4.0.
- promenade: "View across the East River towards Lower Manhattan from the
  Brooklyn Heights Promenade" (2024-05-22), Famartin, CC BY-SA 4.0.
- park_slope: "Park Slope", Mark O'Neill, CC BY-SA 3.0.
- queens_ridgewood: "60th Lane Ridgewood", Kidfly182, CC BY-SA 4.0.
- grand_concourse: "Grand Concourse, Bronx - 20220616", Andre
  Carrotflower, CC BY-SA 4.0.
- st_george: "St. George Ferry Terminal, Staten Island, New York City,
  20231002 1621 1749", Jakub Hałun, CC BY 4.0.
- roosevelt_ave: "82 Street vc", Doug Letterman, CC BY 2.0.
- st_patricks: "Saint Patricks Cathedral in New York - NYC - USA -
  panoramio", diego_cue, CC BY-SA 3.0.
- guggenheim: "NYC - Guggenheim Museum", Jean-Christophe BENOIST,
  CC BY 3.0.

Each file's Commons page is in `tools/reference/views.json` (`photo.page`).

## The winter web game's street furniture

- Models: made by code (`web/blood/props_models.blood`, `props_signs.blood`). Nothing downloaded.
- Posters, labels and screens in `web/public/props/props_art_*.webp`: drawn by `tools/winter/make_props_art.py` with
  invented brands, lettered in Overpass (SIL Open Font License 1.1). The sign and street name images beside them are
  conversions of `assets/signs`.

## The winter web game's Bethesda Terrace

- Models and paint: made by code (`web/blood/bethesda*.blood`, `web/shaders/bethesda.wgsl`), the bronze too (`web/tools/bethesda`).
  Nothing downloaded is in the game. The real ones: Angel of the Waters by Emma Stebbins (1873), the terrace by Calvert Vaux and
  Jacob Wrey Mould, all in the public domain.
- Where things stand: OpenStreetMap and the city data above. Sizes: read off photos, and NYC Parks' pages on the fountain.
- Looked at while modelling, not copied: photos of Wikimedia Commons' categories Bethesda Fountain, Bethesda Terrace and Bethesda
  Terrace Arcade, and of Washington Square Park, by their contributors under the licenses given there.
- Washington Square's fountain (`web/blood/bethesda_washington.blood`) is made the same way; its place and size are OpenStreetMap's.

## The winter web game's holiday show

- "First Snow", the Frostlarks and the Merriwick are invented, with choreography, costumes, hall and scenery made for this game by
  code (`web/blood/show*.blood`, `web/tools/show_dancer.py`). Nothing downloaded.
- Music (`web/public/audio/show_music.m4a`): arranged and synthesized by `tools/winter/show_music.py`, with no samples or recordings. The
  overture and bridges are original. The tunes are in the public domain: "Good King Wenceslas" ("Tempus adest floridum", Piae
  Cantiones, 1582), "God Rest Ye Merry, Gentlemen" (traditional English), "Jingle Bells" (James Pierpont, 1857) and "Joy to the
  World" ("Antioch", Lowell Mason, 1839). The applause, bells and taps are synthesized too.

## The winter web game's Gracie Mansion

- Modeled for this game by code (`web/blood/places_gracie*.blood`, `web/shaders/gracie.wgsl`). Nothing downloaded is in the game; these
  were looked at only.
- Plan and drive: OpenStreetMap contributors (ODbL), the building's outline and the paths of Carl Schurz Park.
- Heights, bays, railings and the front door: Historic American Buildings Survey, HABS NY-461 (Library of Congress, public domain).
- Colors, chimneys, walls and gate, on Wikimedia Commons: "Gracie Mansion snow jeh" (CC0); "Gracie Mansion", LCCN 2011632135
  (Carol M. Highsmith Archive, Library of Congress, public domain); "Gracie-mansion-2007" (CC BY-SA 3.0); "Gracie Mansion"
  3570483518, 3570483716 and 4906895387 (CC BY-SA 2.0) and 4572240397 (CC BY 2.0), first on Flickr.

## The winter web game's subway houses, park houses and fireboat house

- Modeled for this game by code (`web/blood/places_houses.blood`). Nothing downloaded is in the game; no operator's logo is used.
- Where they stand and their outlines: the city data and OpenStreetMap above.
- What they look like: the Landmarks Preservation Commission's reports on the control houses at Bowling Green and 72nd Street
  (LP-0829, LP-1021), and NYC Parks' presentation to it on Stuyvesant Square's comfort stations.

## The winter web game's subway

- Station names, line numbers and their colors are plain facts. The line maps, signs, mosaics and posters
  (`web/public/subway/signs*.webp`) are our own, drawn by `tools/winter/subway_signs.py` and lettered in Overpass and Cinzel (both SIL
  Open Font License 1.1); no logo, map or picture of the operator's is used. Stations, train and people are made by code (`web/blood/subway*.blood`).
- Sounds (`web/public/subway/*.m4a`), the door chime and the drummer's buckets among them: synthesized by
  `tools/winter/subway_sounds.py`, with no samples or recordings.

## Engine

- Godot Engine 4.7 (MIT license), https://godotengine.org.
- WebRTC for the Windows and Mac versions: webrtc-native 1.2.2 by the Godot
  Engine contributors (MIT), the official GDExtension, from
  https://github.com/godotengine/webrtc-native/releases/tag/1.2.2-stable
  (`godot-extension-webrtc_native.zip`, SHA-256
  98e9446921740d995bd9ca1be48798dc3c2ceed51e044a25ce18b3cff11f56e5, as
  GitHub lists it), in `addons/webrtc_native` (its Windows x86_64 and
  macOS libraries only). It is built with libdatachannel 0.24.6 and libjuice
  (Paul-Louis Ageneau, Mozilla Public License 2.0; their source:
  https://github.com/paullouisageneau/libdatachannel and
  https://github.com/paullouisageneau/libjuice), usrsctp (BSD 3-clause),
  libsrtp (Cisco, BSD 3-clause), plog (MIT) and Mbed TLS 3.6.7 (Apache 2.0).
  The licenses are next to it (`LICENSE.*`) and in both downloads'
  `licenses` folder, with the engine's.

### Broad and Wall Streets (web game)

The Stock Exchange (`web/blood/broad*.blood`, `tools/winter/make_broad_street.py`)
is modeled for this project; no model, texture or photo was copied. Looked at for it:
Wikipedia, "New York Stock Exchange Building" (measures and history), and
from Wikimedia Commons "New York Stock Exchange Broad Street facade,
20231002 1720 1842", "New York Stock Exchange August 2017 02" and "04",
"New York Stock Exchange January 2025", "NYSE from Federal Hall",
"New York Stock Exchange 20170311", "New York Stock Exchange Broad Street
facade" and "Wall Street - New York Stock Exchange".

Federal Hall and J. Q. A. Ward's Washington (`web/blood/broad_hall.blood`,
`tools/winter/washington.py`) are modeled the same way. Looked at for them:
Wikipedia, "Federal Hall", and from Wikimedia Commons "George Washington of the
Federal Hall", "Federal-hall-national-memorial-7", "Exterior of Federal Hall",
"Snow covered George (25546150950)", "Statue of George Washington (Wall
Street)" and "Federal Hall NYC 29".
