# New Haven · The river towns

A Godot 4.8 desktop game with a Rust simulation, a private save and player-hosted co-op. The Streamlit project one level up is independent. The desktop game has its own save format and artwork.

## Play with an existing Mac install

The old launcher passed a pack path that the Valley release engine rejects. Quit any open copy of New Haven and keep the original Apple Silicon Valley build in Applications. Unzip New-Haven-Launcher-Fix.zip and replace only Play-New-Haven.command in the New-Haven-Play folder. Keep the original valley.pck. Double-click the replacement launcher and choose **Play**. The launcher also looks for the original pack in ~/Desktop/New-Haven-Play if it is missing beside the script.

**Play** works offline. The first run copies the app to a user-owned staging folder, places the pack in Contents/Resources/New Haven.pck, signs the local copy with an ad hoc signature and checks it before launch. The launcher starts the copied engine with no arguments. Allow about 150 MB for the copy, with space for another copy during updates. Subsequent launches reuse the verified copy. The original app in Applications still opens the original game. Both builds use the same saves. Keep only one running at a time.

**Check for updates** checks the public desktop/living-valley branch on GitHub. A new pack is checked against the SHA-256 from the same branch. This detects incomplete downloads. Only install updates if you trust the branch, as packs contain executable game scripts. The script asks before installing. A failed staging or signing check preserves the previous pack. The launcher is unsigned and the local copy has no Apple notarisation. A Rust helper or engine change may require a new build.

To revert, quit the game and move current.pck out of ~/Library/Application Support/New Haven Updates/valley-v2/ to use the original courier pack again. The next launch rebuilds the playable copy if needed. Save data is separate, in ~/Library/Application Support/Godot/app_userdata/New Haven/.

## Take a delivery

While paused, find the courier in the green hat. Click the road or move with WASD. A gold action sends the courier to that location and does the work on arrival. R interacts with a nearby destination or resident. Moving manually interrupts the current journey. Select a citizen to follow, then Home to resume playing the courier.

1. Click **Harvest wheat** in the field. The field stays cut until dawn. You can harvest once per village per day.
2. Click **Mill wheat**. If the mill is broken, repair it in Economy or take the crop to another village using the left panel.
3. Deliver flour to the bins for up to eight food locally, use the bridge to deliver up to six food to the village with the lowest stock, or sell at the market for nine treasury gold. Each choice consumes the sack. A full granary leaves the sack in hand.

The selected village is where the courier appears. Cargo travels with you and is saved after each completed job. The courier is only available in private play. Shared sessions keep their existing management controls.

## Names in the valley

The river towns have a fictional late-medieval European setting. Founders and successors draw from the same pool of 80 given names. A separate random sequence keeps name selection independent of villages, ambitions and behaviour. Different world seeds create different rosters. Players can still name arrivals freely.

The first load of a version 1 world updates generated resident names. Player names, personal writing and past records stay as entered, so older records may refer to a previous name. After the next save the world uses version 2 and requires this build or newer.

## First five minutes

The private world starts paused on the Valley tab. The left column compares village stocks, the centre is a live 3D map, and the right panel controls the selected village. The bottom feed links each incident to the affected person or town. Click **1×** to run or **Next turn** to move one phase at a time.

1. Select **Water** in the left column. Repair its broken mill for 14 gold. Harvest improves by four sacks per dawn and the blades turn when time advances.
2. Select **Fire** and **Send by river** to move six grain downstream. The transfer costs no treasury gold.
3. Open **Economy** to fund crops or recruit a settler. Each resident consumes two grain per dawn. Shortages cost households money and mobilise political opposition.
4. Use **Council** to change water allocation. A dam helps this village at every downstream village's expense. **Powers** lets you test a drought, rain or flood. Look for changes in the water column and the selected town's harvest.
5. Keep every village fed for six consecutive dawns to earn 36 gold. A storm damages a mill each season. Watch the crisis reports and the lowest-stock shortcut.
6. Select a resident on the map to follow them. **Talk** allows a recommendation or an invitation. **Home** returns to the village view. Drag to pan and right-drag to orbit.

## Shared play

Open **Private world** in the top bar. On one computer choose **Host public world**. Up to seven other participants can choose **Join public world** using that host's reachable IP address. Use the same build and a trusted local network. The session uses ENet on UDP 23758. Anyone able to reach the host can join, see shared character details and spend common resources. There are no accounts, private access codes, public discovery service or hosted cloud instance. Keep personal information out of shared characters.

The host controls speed, petitions and direct conversations. Guests can follow residents, change policies, fund projects and exercise powers. Shared time continues through menus. Unanswered shared petitions expire at the end of their day. Leaving restores the private valley. The host saves the public world separately at `user://shared-valley.json` and must remain online for the session to run.

## Residents

Choose another village on the left to visit another stretch of river. **Arrival** adds up to two original residents per village. Their chosen ambition persists for their lifetime. Turn on Ruthless for a less scrupulous default strategy. Set Faith and name a religion to start recruiting. Free text is passed to Ollama only. In Instinct mode the structured choices drive decisions.

Click a citizen to follow. Tab cycles, F releases or resumes the camera, T opens conversation and Space pauses. Scroll to zoom, drag with the right button to orbit and middle button to pan. Menus pause private time. A new day has three encounters. A year is 12 days. Every three days a petition appears. Private time pauses at the deadline until a decision is made. Council elections use influence and trust. Stalls earn five coins a day, up to 25 stalls. A majority can levy a dividend. Dams divert water from every downstream village. Canals improve local fields. Both need renewal.

## Local AI

Start Ollama and install a local model with `ollama pull qwen3:4b`. Enter that name in **Settings / Help**, then enable local AI for the session. A lighter option is `qwen3:0.6b`. The model and Ollama are separate downloads. Use a local model if you require offline inference.

For AI the game calls the local Ollama generate endpoint on port 11434. It sends the character's instructions, recent memories, relevant state and the player's question. One request runs at once. Automatic planning rotates among watched residents and arrivals. Replies can plan one to four moves from the engine's twelve supported verbs. Rust checks the moves. The engine resolves actions in the world, including failures. AI plans are advisory, with explicit player recommendations taking priority. Expired requests, invalid responses and unavailable models count as misses in Profile. Slower hardware benefits from 1× speed or pause. In-world speech bubbles are authored responses to the actual encounter. Use Talk for free-text model conversation.

## Build and test

Use a recent stable Rust toolchain and Godot 4.8. Run from this directory.

```sh
cargo build --locked --release
touch target/.gdignore
godot --headless --import
cargo test --release
godot --headless -- --smoke
godot --headless -- --smoke --clicks
godot --headless --fixed-fps 12 -- --smoke --courier
bash test-mac-launcher.sh
godot
```

On Apple Silicon run `bash build-mac.sh` with Godot.app in Applications and the matching export templates installed. Set GODOT to override the executable. This creates an ad hoc signed local app in dist. A public release would require Apple signing and notarisation. The Rust executable must be next to the exported Godot executable. Source builds on Linux use the same Cargo and Godot commands above. Optional integration check with Ollama running and qwen3:0.6b installed: `godot --headless -- --smoke --ai`. Check the AI count separately from the UI smoke result.

The simulation process communicates via newline-delimited JSON on private pipes. It advances at encounter boundaries. One bounded snapshot crosses the pipe per command, never per render frame. The game reads an earlier `user://valley-1.json` if needed and leaves that file intact. The new save at `user://valley-2.json` is replaced at dawn, on request and on exit. It holds up to 30 resident slots, seven memories per resident and 36 news entries. A successor reuses the same slot. An optional catch-up in Settings on return simulates one round per 20 minutes away, capped at nine rounds and interrupted by petitions.

## Experiments and limits

Run `target/release/haven --experiment > bench/experiment.csv` for ten seeds, six treatments and 50 compressed years each. All runs use Instinct. The control works routinely. The intervention changes one initial resident's goal and the faith treatment also assigns a new creed. The first citizen starts at age 22. Attempts, failures and peak cash end at that individual's death. Followers and village metrics are measured at the end. The mortality lottery, permanent household slots and a four-person starting village limit what the results can establish. These are balancing probes, not evidence about real societies.

This build focuses on following residents and changing their next encounters. Villages share water but meetings are local. An heir is a replacement resident, without a family tree. Faith is affiliation, recruitment and patronage. Full doctrines, autonomous wars, procedural institutions, migration, embedded inference, audio and multi-save timelines are future work. The sim uses stylised accounting and scripted fallback strategies. A model cannot invent executable mechanics.


## Regression checks

The click test drives the interface through mouse events. It checks village selection, repairs, purchases, weather and following. For a shared-world check start `godot --headless -- --smoke --host-test` and then `godot --headless -- --smoke --join-test` within two seconds on the same machine. The host should report 28 grain and the guest should return to its own 18. Tests skip disk saves. Always check the output for assertion errors.


## Maintaining the Mac pack

From desktop, export with Godot 4.8 and keep the Rust protocol compatible with the installed Valley release. Run the tests above before publishing. Commit both release files together on desktop/living-valley after verifying the exported pack. The launcher always checks this branch.

```sh
mkdir -p ../releases
godot --headless --export-pack Mac ../releases/valley.pck
shasum -a 256 ../releases/valley.pck | awk '{print $1}' > ../releases/valley.sha256
```

The shell test substitutes the Apple tools and a strict executable stub that rejects any launch arguments. For a native acceptance test, use the exported release app on an Apple Silicon Mac, exercise both launcher choices and confirm that Play shows the green courier and Harvest wheat. The editor alone cannot verify release-template launch behaviour. Keep the launcher's initial pack digest pinned to the original New-Haven-Play.zip when publishing future updates.
