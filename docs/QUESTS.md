# Christmas quests

How to build one: "Quests" in [WEB.md](WEB.md). Done: the Christmas market, ice skating, the kickline show, bringing home a tree (with the
ornaments and Christmas Eve), the tree lighting, the carols.

Asked for by the user: traditional Christmas things to do in the city, as an ordinary person (no superpowers).
They named ice skating, the Christmas market at Bryant Park, a trademark-safe version of the Rockettes, a snowball
fight, "etc". The rest below are proposals.

| Quest | Where | What you do |
| --- | --- | --- |
| Ice skating (asked; done, `skating*.blood`) | Bryant Park, Rockefeller Center, Wollman Rink | Rent skates at the stand by the gate, skate as long as you like, take Posy (seven) once round by the hand, hand the skates back |
| Christmas market (asked; done, `market*.blood`) | Bryant Park | Nora, by the tree, has a list of four presents: buy them at the stalls, have a hot chocolate, hang a star on the tree |
| The holiday kickline show (asked; done, `show*.blood`) | The Merriwick, a music hall of our own on Sixth Avenue at 51st | Buy a ticket, follow the usher to row six, and see the Frostlarks dance First Snow (under three minutes); come out into the evening |
| Snowball fight (asked; done, `snowballs*.blood`) | Sheep Meadow, Central Park | Josie's side is one short: scoop, throw and duck behind snow walls, knock the hats off the others' three snowmen before they get yours, then cocoa by the sled |
| Light the big tree (agreed; done, `lighting*.blood`) | Rockefeller Center | Dot, the electrician, needs her last cable run to the switch; the lever takes two, so find June behind the coats; count down with the crowd and light it |
| Bring home a tree (agreed; done, `home*.blood`) | Luc's tree stand, Broadway at W 78th Street; home is behind the red door on W 78th, past Amsterdam | Have firs held up and turned, pick one, watch it netted, carry it home on the shoulder or the bike, set it up, string the lights, hang ornaments where you like |
| Window displays (proposed) | Fifth Avenue | Walk the holiday windows |
| Carols (agreed; done, `carols*.blood`) | Six corners of the Village, each within eight minutes' walk of Washington Square Arch, where it ends | Bea's choir is scattered over the Village: find them by ear and by what others heard, in any order. They sing Silent Night at the arch in the evening, fuller the more have come; take a songbook and sing along. Passersby gather to listen, and clap. Singers met before Bea will talk, but can't be asked along until she has sent one |
| Build a snowman (done, small quest 11) | Central Park | Roll three balls, find a hat, scarf and carrot |

How "done" reads in the saved numbers (`stage.keep`): `lighting:1,step,times,on`, done when the third number is 1 or more. `carols:1,found,times,most,on,told`, the same: the third number is how many times all
six groups have sung (`found` and `told` have a bit for each corner, `most` is the most groups that ever sang).

Rules
- No real brands: the troupe and its hall get invented names, costumes and choreography, and no "Rockettes" or "Radio City" in
  the game's text, code or art. The same goes for shops, windows and songs (public-domain carols only).
- Found by walking up to them, or from a small list; never forced, no nagging markers. Progress is kept in the browser.
- All playable by touch on the phone tier, with smaller crowds.

## The first morning (asked for by the user; done, `home_story.blood`)

- The game begins at home, not on the street: one has just moved into the parlor floor of a house on W 78th, it snowed all night, and there's a letter from
  Lorraine, who had the rooms for fifty winters and filled an album in each by saying yes to people. The album and the ornament box are the
  player's now, and there's no tree: see Luc, on Broadway. That is the only pointer, and ignoring it is fine.
- It's a one-bedroom (asked for by the user): one wakes in the bedroom, and walks through the hall, past the bathroom and the kitchen, to the letter
  in the parlor. The red door is straight ahead from the bed on. The opening is meant to take no longer for it, so the look round from the bed is short.
- Nothing in the rooms is required: the windows on the street and on the yard, the kettle, the box marked Kitchen, a line each. A coat, and out.
  About a minute and a half with everything, twenty seconds in a hurry, skippable at any point.
- Out on the stoop: the light up the street, the quiet (traffic comes back over a minute), a neighbor shoveling, the title. (No bike: the nearest docks are round the corner on Amsterdam at W 79th, about 100 m.)
- The neighbor has done one's steps, and his own beside them are still under the snow. Doing them (asked for by the user) is offered after
  "Good morning", never pushed; he's out there on every visit until they're done, and then says who he is.
- Everybody sees it once. Whoever has progress keeps it, and wakes in rooms that are lived in; the letter was written before either of them.
- Every visit after that starts in the parlor, up and dressed, a few steps from the door.
- When Christmas Eve is over Lorraine's card lies by the album, and answers the letter. Both can be read again any time.

## Ornaments and Christmas Eve (agreed; done)

- Every finished quest gives one ornament of its own for the player's tree at home: the market a wooden star's twin, skating a
  pair of skates, the show a dancer, the snowball fight a snowball in mittens, the tree lighting a glass bulb, the carols a bell.
- The home tree quest owns all of this (`web/blood/home.blood`). It reads the saved progress of the other quests, so they need no
  code for it; ornaments earned before there's a tree wait in a box at home.
- When all the asked and agreed quests are done and their ornaments hung, it's Christmas Eve: snow falls, traffic thins, the city goes quiet,
  and the people the player helped come round the tree. Afterward the city stays open to walk, and quests can be done again.
- It's offered, never sprung: with all six on the tree, the chair beside it says "Sit down. It's Christmas Eve". Walking ends it early.
- Order never matters, and nothing pushes the player along.

## Small quests and the album (asked for by the user)

Small quests take up to three minutes, are met by chance while walking or riding, and end in a warm moment. They're listed under
"Small things" only once met. None counts toward Christmas Eve. 7 to 12 are done (`errands*.blood`, `snowplay*.blood`).

| Number | Quest | Where | What you do | File |
| --- | --- | --- | --- | --- |
| 7 | The lost mitten | The Village | Follow small footprints in the snow to the child who dropped it | `errands.blood` |
| 8 | Three parcels | From a shop on the Upper West Side | Deliver by bike, reading door numbers; no timer | `errands.blood` |
| 9 | A push | A side street | Help push a taxi out of a snowbank | `errands.blood` |
| 10 | The stoop | Harlem | Shovel an old neighbor's steps | `errands.blood` |
| 11 | Build a snowman | Central Park | Roll three balls, find a hat, a scarf and a carrot; it stays there | `snowplay.blood` |
| 12 | Sledding | Pilgrim Hill | Borrow a sled, steer down, walk it back up | `snowplay.blood` |
| 13 | Holiday windows | Fifth Avenue | Hot chestnuts from a cart, then moving scenes in five windows | `windows.blood` |
| 14 | The photograph | By the big tree | Take a family's picture for them, framed by you | `photo.blood` |
| 15 | Eighty-six, everybody out | Empire State Building, W 34th St | Augie ran car six for 31 years and looked out twice: three things to find for him through the coin viewers on the terrace, the last a yellow duster in a window | `decks_empire.blood` |
| 16 | Three blinks | One World Trade Center | From the observatory, blink Marisol's flashlight at the last boat home, and count what comes back | `decks_trade.blood` |
| 17 | The beam with her name | Hudson Yards, W 33rd St | Go out on the sky deck's glass floor with June, slowly: her father chalked her name on a beam under it | `decks_edge.blood` |
| 18 | The lady with the cake | Down any stairs of the subway | Winnie's glasses are fogged: ride three stops with her and tell her which is hers | `subway_quest.blood` |
| 19 | Your neighbor's steps | W 78th St, the stoop beside yours | Sam shoveled yours on the first morning; do his. Under a minute | `errands_favor.blood` |

**The album** (achievements, `album.blood`; done): a scrapbook of 52 postage stamps, on the page (J, or "Open the album" in the
settings) and as a real book on the parlor table. A stamp comes with one quiet line and a soft sound, never a banner. They reward noticing, wandering and kindness, not
grinding: every quest, big and small; places reached on foot; long walks and rides; all three rinks; weather and hours; small jokes. A
few are blank with a hint until found. Ones already earned by saved progress are given at once. Each small quest finished also hangs a
paper snowflake in the parlor window.

Quests 13 and 14 as built: Rosalba sells chestnuts at Fifth and 49th and can't leave her coals; one looks properly at all five windows
(bears in a workshop, a village and its train, skating foxes, a paper sea, an old street) and tells her which was best. The Okafors
stand by the rink; one takes their camera, steps back until all four and the star are in the frame, says something funny and takes it.
The best picture is kept in the album, in this browser and nowhere else (the last three).

Quests 15 to 17 as built: each starts at its own building's street door, and all it asks for is up there. An elevator takes 7 to 14
seconds, the edge is always safe, and the elevator is offered at any time; what's done stays done. Afterward one goes up whenever one
likes, at any hour and in any weather: "Look closer" narrows the eyes and names what one looks at. Saved: `empire:1,step,times,active,seen`,
`harbor:1,step,times,active`, `skydeck:1,step,times,active`. In play the two newer decks are only "the observatory" and "the sky deck".
