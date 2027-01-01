## 1.42.0
- Firework layouts are now one list. The launcher menu (L) and the Show Manager show the same layouts with the same buttons. Needs the newest server plugin, which turns the old saved layouts into layouts of that list (nothing is deleted).
- "Save Layout" keeps the launchers as they are on the map now. Until then the list says "not saved", and "Undo changes" goes back to the last save. "Save as" keeps them under a new name.
- "Hide" takes all launchers of a layout off the map without deleting it, and "Show" puts them back. If there are changes that are not saved, it asks first. This replaces Put away, Bring back and Remove all.
- The launcher menu says which layout the launcher is in, and has a button that opens the Show Manager at that launcher.
- Launchers that are in no layout can be saved as one where they stand, or added to the grid of a layout. Up to 30 layouts.
- The Show Manager, its timeline and the launcher menu can be dragged by the title or any empty place, and stay where you put them. Double click the title to put them back.

## 1.41.0
- Show Manager: a show can be started at any moment, as if it had been going that long. Click the times on the timeline (or an empty place) to put the green mark there and press "Play from". "Play from selected" starts one second before the selected launcher's part. Starting again takes the place of the show that is going. Needs the newest server plugin.
- "Only for me" plays it on your screen only, so you can test while others are around. "Stop" ends the show.
- While it plays, the window folds down to the timeline and you can walk and look around. "Back to editing" opens it again.
- The chat command !fireworks takes a time too: !fireworks 1:30.

## 1.40.0
- Show Manager: three new buttons for the whole open layout (they need the newest server plugin). "Put away" takes its launchers off the map while the layout keeps them, "Bring back" puts them where they were, and "Remove all" removes them for good, after asking once more.
- Launchers that are put away don't fire and don't count toward the 100 on the map. The Layout list shows how many launchers each layout has out and put away.
- Fixed: after making a new layout, the window could jump back to another layout, so the next launchers went into that one. This happened with names over 24 characters, names that were taken already, or when the server answered late.
- The window says which layout a launcher was placed in, and tells you when a layout name is taken.

## 1.39.0
- Show Manager: every launcher shows how big its burst gets, drawn on the ground at real size: a circle for round bursts, and letters, faces, hearts and stars as the shape itself, so a word can be read while you put it together (as seen from the bottom of the screen). The launcher on your mouse has it too, when placing and when moving. A dashed line shows how far a burst can end up because of its Spread. The "Burst sizes" box turns it off.
- The selected launcher's information says how wide its burst is and how far Spread can move it.
- Letters now burst at exactly the height and size that is set (other shapes still vary a little), so the letters of a word stand on one line.
- Fixed: opening another launcher's settings, or loading saved ones, while the start delay was still being typed in kept the old delay, and Save wrote it to the other launcher.

## 1.38.1
- Fixed: turning the weather/theme off and on again with the cloud button during a fireworks show lost the rest of the show. It now picks up where the show is for everyone else, also when the show began while it was off.
- Fixed: leaving the server and coming back during a show did not sync it again without restarting the game.

## 1.38.0
- Show Manager: old launchers can be pulled onto the grid. Choose the loose launchers on the map or a saved layout next to "Pull onto grid": each goes to the free spot nearest to where it stands, on the ground, and can then be moved like any other. Launchers that are on the map already are not doubled.
- Saved layouts remember the grid and the levels of launchers from the Show Manager (needs the newest server plugin, like the line above).
- The Show Manager opens where you stand, with the grid at the height of your feet, instead of at the center of the layout. The first time it picks the layout nearest to you.
- The grid and the view from above now reach the whole map with its ocean (they stopped 141 m from the center), and the view zooms out further.
- Fixed with the Calico mod: from above, the high quality water was sand-colored instead of blue unless you zoomed in close.
- Fixed: the high quality water was drawn over the grid, and over fireworks in front of it.
- Fixed: the bottom border of the panel's buttons was cut off at some window sizes.

## 1.37.0
- The panel is more compact: the small icon buttons (admin, commands, message color, fireworks shows, weather, leaderboard) moved into a little menu. Press the new < button under the :: grip to slide it out beside the panel, and again to put it away. It remembers whether it was open. The buttons do what they always did.
- The Shows button is now a small firecracker.
- The two rows of the panel line up, and the panel is never wider than it needs to be.

## 1.36.0
- Show Manager: a timeline along the bottom of the screen shows the whole show. Every launcher that joins shows is a bar in its own color, from its first rocket to its last spark, with a mark for every volley. All of them are visible at once, even with 100 launchers.
- The selected launcher turns gold and its part of the show lights up. Click a bar to select its launcher (the list and the view from above follow), or point at one to see its times. The mouse wheel zooms in on a part, dragging moves along, and Show all goes back. A red line shows where a running show is.
- The launcher list now also has the launchers that are not in the open layout, in gray. They fire in the same show, and you can look at and edit them from here.
- Less work every frame with many launchers.

## 1.35.0
- Show Manager: you now look straight down from above while a layout is open. WASD moves the view (Shift is faster) and the mouse wheel zooms. Treetops and roofs are cut away so you can see where you place things. Untick "Look from above" for the normal view.
- The grid starts at the level of your feet and stays flat. It still lights up around your mouse, but the mouse no longer changes its height: Q raises it a level and E lowers it (25 cm a level, hold for more).
- Launchers on a grid stand exactly on their spot and at the level you chose (they were moved onto the ground and rounded to 10 cm before), so neighbors really touch. Grabbing a launcher keeps its level unless you press Q or E.
- Launchers of the layout are outlined, the selected one in gold, and a new one shows right away. Clicking a launcher in the list moves the view to it.
- Fixed: clicking on the HUD or the launcher settings no longer places a launcher behind them, and letting go over the window no longer leaves a launcher stuck to the mouse.
- Needs the newest server plugin for the levels and exact spots.

## 1.34.0
- New: Fireworks Show Manager (admins only). A "Shows" button on the HUD opens a window to make a layout around where you stand, with a grid drawn in the world (each grid square holds 3 x 3 launcher spots, one launcher wide each, so launchers can sit right next to each other).
- Place mode: a ghost launcher follows your mouse and snaps to a spot; click to place. Grab and move mode: press on a launcher and let go on another spot. Select mode: click a launcher to see it.
- The launchers of a layout are listed in the window; click one to see its settings without walking up to it, and Edit settings opens the usual launcher menu. The old L menu, saved launcher settings and saved layouts still work.
- Needs the updated server plugin (!fwgrid). The timeline comes in the next version.

## 1.33.4
- Fireworks launcher menu: clicking into a delay box now clears it whatever number is in it (an empty box counts as 0).

## 1.33.3
- Fireworks launcher menu: clicking into a delay box that shows 0 clears it, so you can type right away (it goes back to 0 if you leave it empty).

## 1.33.2
- Fireworks launcher menu: the start delay boxes now count as you type (the delay label updates at once) and whatever is in them when you press Save or Save and fire. Before, the number only registered after clicking another box.

## 1.33.1
- Fireworks launcher menu: typing the letter L in a name or number box no longer closes the menu (L still closes it when you are not typing, and Escape always does).

## 1.33.0
- Fireworks launcher menu: Saved layouts. Save layout keeps every launcher on the map (up to 100: where each stands and all its settings) under a name; Apply replaces all launchers with a saved layout; Delete removes it. Stored on the server in a readable fireworklayouts.txt. The older saved settings row is now called Saved launcher settings (one launcher's settings). Needs the updated Map Themes plugin.

## 1.32.0
- Fireworks launcher menu: saved configurations. Type a name and press Save as to keep the settings, Load... brings one back, Delete removes it. They are kept on the server (a readable fireworkpresets.txt, one section per configuration), so every admin sees the same list. Needs the updated Map Themes plugin.
- Up to 100 fireworks launchers (was 40); more rockets and bursts can fly at once in a big show.

## 1.31.0
- Map Themes: ten themes can now be switched and configured on the server: winter, christmas, halloween, valentines, newyears, fourthofjuly, spring, summer, fall and easter. Each has its own dates, snowfall, snow blanket, falling particles (leaves, petals, confetti, fireflies, hearts, embers) and sky tint, so for example summer can have snow.
- New falling-particle effects and a configurable sky color for any theme. Older HUDs still see winter and christmas only. Needs the updated Map Themes plugin on the server (!mapset).

## 1.30.1
- Fireworks launcher menu: the start delay is now three separate boxes for hours, minutes and seconds (minutes and seconds stop at 59, hours at 1; the total is at most one hour). Replaces the single text box of 1.30.0.

## 1.30.0
- Fireworks launcher menu: the start delay is now a text box. Type 90, 90s, 5m, 1h30m, 1:30:00 and so on (a bare number is seconds, up to one hour).
- Players who join or rejoin (for example after a crash) while a fireworks show is going now catch up with it: the server sends the running show with how far along it is, rockets that already flew are skipped and the rest fire in step with everyone else, without restarting the show. Needs the updated Map Themes plugin.

## 1.29.0
- Fireworks launcher menu: the start delay in shows can now be up to an hour (tenths of a second up to 10 s, then seconds, then 10 second steps).
- New shapes: the letters A to Z, and a wolf, raccoon and panda face. The Shape setting is now a drop-down list.
- New Shape mode: one shape, the chosen shapes in turn, or a random one of the chosen shapes (tick them in the new list; none ticked means any shape). Needs the updated Map Themes plugin on the server; older HUDs show the closest classic shape and cut delays at one minute.

## 1.28.1
- The panel now gets a scrollbar when it would reach the bottom of the screen (for example with the Chalk menu or the admin lists open). Scroll with the mouse wheel or drag the bar.
- The Buy menu moves beside the panel when there is no room under it.

## 1.28.0
- New fireworks sounds, built from real fireworks recordings, each with a few variations:
  - Explosion: a sharp snap, a mid-low thud, one soft echo and a rumbling tail.
  - Crackle: fuller pops, each its own size, with a sharp snap and a faint outdoor ring.
  - Whistle: a rich tone that falls in pitch, breathy at first, then a sudden stop with two quick echoes. It plays at its own pitch instead of being sped up for high rockets.
- Fireworks sounds get quieter with distance but no longer pan with the camera: the same whichever way you face.
- The sounds are made in the background while there are launchers on the island, so the first show doesn't stutter.

## 1.25.1
- Fireworks effects are read as on/off boxes, so effects added in later versions can't turn every effect on in this one. Effects this version doesn't know are kept when a launcher is saved from it.

## 1.25.0
- Fireworks. Admins place launchers with `!mapadd launcher` (they show in every theme). Stand next to one and press **L** to set it up: shape (peony, ring, willow, palm, heart, star, crossette), color with a slider (white at the left end), two colors / rainbow / random, height, burst size, sparks, burst time, rockets at once and their spread, volleys and the time between them, the start delay in shows, and effects (crackle, glitter trail, strobe, flash, whistle, falling glitter). A preview window keeps firing it as you change things. **Save** or **Save and fire**.
- `!fireworks` starts a show from every launcher that joins shows (`!fireworks stop` ends it), `!fwfire <id>` fires one, and players can buy a show with wolf coins in the shop.
- Everyone with the HUD sees the same rockets at the same moment; sounds are made in the game, and the boom arrives after the flash, as far away as it is.
- The cloud button also turns fireworks off for you.

## 1.24.2
- Fixed the candy canes showing their inside (they looked hollow, like a concave tube, from every angle).

## 1.24.1
- The candy canes are one smooth piece now: the curve of the hook no longer looks broken, and the red and white stripes spiral smoothly round it.

## 1.24.0
- **Cloud button: turn the weather/theme off or on.** While the server has a seasonal theme on, a small cloud shows next to
  the color button. Click it to turn off the snow, falling snow, decorations and snow crunch for you only (handy if your
  game runs slowly with all the particles); click again to bring them back. Everyone else still sees them, and your
  choice is remembered.

## 1.23.6
- Fixed the snow flickering in stripes when you're high up in the sky (the snow layer and the ground fought over which
  one is in front far away).
- Snowflakes are soft and round now, and the big distant flakes fade out when they drift close to the camera (they
  looked like big white squares).

## 1.23.5
- A softer snow crunch: smooth, low and gentle, without the sharp clicks.

## 1.23.4
- The snow crunch now starts right away when you run onto the snow (it used to wait until you slowed down).

## 1.23.3
- Fixed the snow crunch not playing with Calico installed (Calico keeps the step sounds outside the player while they are not playing).

## 1.23.2
- The snow crunch footsteps are much deeper: lower pitch and a soft, low "pressed snow" sound under the crackles.

## 1.23.1
- The snow crunch footsteps are a little lower in pitch (deeper).

## 1.23.0
- **Snow crunch footsteps.** While the snow blanket is on, footsteps crunch when you (or anyone near you) walk on snow on
  the main island: a few different crunches, with a short, lighter one for sprinting. It uses the game's own step timing,
  position and sound volume, and goes back to the normal footstep on the chalk canvases, on steep ground, indoors and
  when the snow is turned off.

## 1.22.2
- **Falling snow now shows in the game.** It looked for the camera in the wrong place (the game draws the world in its own
  viewport), so it never followed you.
- **Snow on the tree tops with Calico.** Calico's GPU instancing draws the trees, logs, rocks and benches in batches; those
  now get snow too.
- **The chalk canvases stay clear of snow**, so the chalk shows and you can draw on them.

## 1.22.1
- **Snowfall across the whole map.** Besides the close flakes around you, a wide layer of bigger flakes now falls across
  about 160 m around you, so it snows everywhere you look, out to the fog.

## 1.22.0
- **Snow blanket.** In the winter and christmas themes the whole main island is covered in snow: the ground, paths,
  roofs, benches, rocks and the tops of the tree canopies (the snow sways with the leaves). Steep sides, tree trunks and
  cliffs keep their colors, the edges are patchy, the water stays open, and chalk canvases are left alone. The sky turns
  a cooler winter white while it's on. The decorations only get snow on flat tops, so the Christmas trees stay green.
  Admins turn it on or off with !mapsnow (needs the updated Map Themes plugin; it's on by default).
- Fixed the falling snow sometimes not showing.

## 1.21.0
- **Seasonal map decorations.** On a server with the Map Themes plugin, a seasonal theme shows decorations on the main
  island: Christmas trees, snowmen, presents and candy canes, plus gentle snowfall. Only players with this mod see them;
  they're decorations only and have no collision. Admins place them with !mapadd and switch themes with !maptheme
  (both in the ? list, with hints). The server sends them straight to each player, so nothing extra goes into the
  Steam lobby data.

## 1.20.1
- **Recent changes: type the time.** The five time buttons are replaced by a small box: type 5m, 2h, 1d (minutes, hours, days) or
  "all" (everything the server remembers, 48 hours) and press Enter or Show. It starts at 1h; anything that is not a time is put back.

## 1.20.0
- **Chalk menu: your saves fold away.** The "My saves (n of max)" line is now a button: click it to hide or show the list,
  so a long list no longer pushes the rest of the menu off the screen. It remembers if it was folded.
- **Chalk menu: Recent changes (admins).** A new section shows who changed the chalk in the last 15 minutes, hour, 6, 24 or
  48 hours: each player with how many changes, on which canvases and how long ago (the server itself is listed too, for
  admin clears and loads). The menu gets wider while it is open and the list scrolls.
- **Easy roll back (admins).** Pick a player in the list, a time, and a canvas (or All), then **Check** (tells you in chat what
  it would do, changes nothing) or **Roll back** (second click to confirm). Chalk that somebody else drew over afterwards is kept.
  Needs the server's Chalk Observer plugin with the chalk history (and the new Cove.exe/Cove.dll).

## 1.19.3
- The folded wolf button is now 34x34, the same size as the folded button of the Plushie mod.

## 1.19.2
- The message colour bar is half as thick and the **Reset** button next to it is slimmer to match.
- The folded wolf button is now the same size as the other small buttons (shield, ?, colour).

## 1.19.1
- **Message colour:** the slider now also reaches **white** (left end) and **black** (right end), next to the hue rainbow.
  The default stays the server's sky blue.

## 1.19.0
- **Fold the panel:** click the `::` handle (without dragging) and the panel folds into a small wolf-face button in the
  same spot. Drag the button to move it, click it to open the panel again. It remembers if it was folded.
- **Chalk menu: Clear.** Admins get a small **Clear** button next to the canvas numbers that wipes the picked canvas
  for everybody (second click to confirm). Needs the server's ClearChalk plugin.
- **Message colour:** a small round swatch next to the **?** button opens a thin hue slider for the colour of server
  messages in your own chat. The default stays the server's sky blue, **Reset** brings it back. Only new messages change.

## 1.18.1
- Admins: **Ban** in the player list now opens a box for the reason (optional). The Ban button in the box, or Enter, sends the
  ban with the reason, which is written to bans.txt and shown in the Bans list. Click Ban again to close the box. The reason
  is saved with any server, the Bans list needs the updated server.

## 1.18.0
- Admins get a **Bans** button at the top of the admin panel (shield) that shows the server's ban list from bans.txt,
  newest first. Each ban has an **Unban** button (a second click confirms) and a **Reason** button to add or change the
  reason shown under the name. Needs the updated server (it adds the hidden !banlist and !banreason commands); on an
  older server the list says it got no answer.

## 1.17.2
- The HUD's hello to the server (used for buffs) is only sent to servers that understand it, once on arrival and then every
  5 minutes instead of every 30 seconds. It no longer fills the server console or gets "Command not found" from older servers.

## 1.17.1
- Hover over an item in the Buy menu to read what it does (buffs, meteor, rain cloud...). The server supplies the text,
  so it needs the updated Feed plugin; with an older one the Buy menu looks as before.

## 1.17.0
- Buffs in the Buy menu: the server can now sell the game's own drink effects (Speed Drink, Speed Burst, Lucky Catch, Big
  Catch, Deluxe Catch with extra XP, Bouncy, Mega Bounce). They work exactly like the drinks, for the same time, but need
  no item, and they are never saved. The HUD tells the server it can apply them; players on an older HUD are not sold
  buffs. Needs the updated Feed plugin on the server.

## 1.16.5
- Admin panel: the list now starts with "Players online: N", the total number of players on the server (you included).

## 1.16.4
- Catch coins: every fish you catch earns wolf coins on Wolf Park, by quality: Normal 1, Shining 2, Glistening 3,
  Opulent 4, Radiant 5, Alpha 6. The HUD tells the server what quality you caught; the server checks that it saw you
  land that fish and pays each catch once. Needs a server with catch coins turned on.

## 1.16.3
- The command list is in alphabetical order.
- Clicking a command sends it to the server right away, no typing. Commands that need more (a player, an amount, a
  name...) open a small box under them with a hint of what to type; press Enter or Send.
- Commands that affect everyone (exit, clearchalk, clearoutside, reloadplugins, ban, say) are red and need a second
  click.

## 1.16.2
- The command list is more compact: a smaller font, at most a few rows tall (less near the bottom of the screen) with
  a scrollbar, and every command is a button you can click to type it in chat.

## 1.16.1
- New **?** button left of the title (next to the admin shield for admins): a list of every command you can use on
  the server, with what it does. Click a command to have it typed in chat for you.
- It asks the server with !help in the background and shows the answer in the list instead of in chat, so it works
  without any server update.

## 1.15.0
- New **Chalk** button: a menu for your chalk saves. Pick a canvas (it starts on the nearest one), type a name and
  **Save**, or **Load**, **Share** or **Delete** any of your saves. Loading, deleting and saving over a save ask for a
  second click. When someone shares a save with you, **Accept** and **Decline** show up in the menu.
- Admins get an **All players** list in the Chalk menu: everyone who has saves, online or not. Click a name to see
  their drawings and load or delete them.
- Needs the updated Chalk Saves plugin on the server.

## 1.14.3
- New description: the player panel for Ether's Wolf Park.

## 1.14.2
- The mod has its own GitHub repository now: https://github.com/faytleingod499/WolfparkHUD
- Released under the MIT License: you're free to copy, change and share your own versions.

## 1.14.1
- The description now notes that this mod was created with the assistance of AI.

## 1.14.0
- Admins get a shield button left of the title. It opens a list of everyone on the server (except the host)
  under the panel, with **Kick** and **Ban** beside each name. Ban asks for a second click. Uses the
  server's own kick and ban commands.

## 1.13.1
- First Thunderstore release.
