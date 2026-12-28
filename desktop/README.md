# New Haven · The river towns

A single-player Godot 4.8 desktop prototype with a Rust simulation. The Streamlit project one level up is independent. The desktop game has its own save format and artwork.

## Names in the valley

The river towns have a fictional late-medieval European setting. Founders and successors draw from the same pool of 80 given names. A separate random sequence keeps name selection independent of villages, ambitions and behaviour. Different world seeds create different rosters. Players can still name arrivals freely.

The first load of a version 1 world updates generated resident names. Player names, personal writing and past records stay as entered, so older records may refer to a previous name. After the next save the world uses version 2 and requires this build or newer.

## First five minutes

Watch Ines try to get ahead in Earth in the opening world. Select their counterpart with **Meet them** and look at their Profile. Go back to Ines, recommend an action in **Talk** and arrange who should meet him next. The recommendation affects the next round. An invalid attempt can fail publicly and cost money or trust. Use **Stories** to compare your favourites and view council news.

Choose **Villages** to visit another stretch of river. **Arrival** adds up to two original residents per village. Their chosen ambition persists for their lifetime. Turn on Ruthless for a less scrupulous default strategy. Set Faith and name a religion to start recruiting. Free text is passed to Ollama only. In Instinct mode the structured choices drive decisions.

Click a citizen to follow. Tab cycles, F releases or resumes the camera, T opens conversation and Space pauses. Scroll to zoom, drag with the right button to orbit and middle button to pan. Menus pause simulation time. A new day has three encounters. A year is 12 days. Every three days a petition interrupts time until resolved. Council elections use influence and trust. Stalls earn five coins a day, up to 25 stalls. A majority can levy a dividend. Dams divert water from every downstream village. Canals improve local fields. Both need renewal.

## Local AI

Start Ollama and install a local model with `ollama pull qwen3:4b`. Enter that name in **Settings / Help**, then enable local AI for the session. A lighter option is `qwen3:0.6b`. The model and Ollama are separate downloads. Use a local model if you require offline inference.

The game calls only the local Ollama generate endpoint on port 11434. It sends the character's instructions, recent memories, relevant state and the player's question. One request runs at once. Automatic planning rotates among watched residents and arrivals. Replies can plan one to four moves from the engine's twelve supported verbs. Rust checks the moves. The engine resolves actions in the world, including failures. AI plans are advisory, with explicit player recommendations taking priority. Expired requests, invalid responses and unavailable models count as misses in Profile. Slower hardware benefits from 1× speed or pause. In-world speech bubbles are authored responses to the actual encounter. Use Talk for free-text model conversation.

## Build and test

Use a recent stable Rust toolchain and Godot 4.8. Run from this directory.

```sh
cargo build --locked --release
touch target/.gdignore
godot --headless --import
cargo test --release
godot --headless -- --smoke
godot
```

On Apple Silicon run `bash build-mac.sh` with Godot.app in Applications and the matching export templates installed. Set GODOT to override the executable. This creates an ad hoc signed local app in dist. A public release would require Apple signing and notarisation. The Rust executable must be next to the exported Godot executable. Source builds on Linux use the same Cargo and Godot commands above. Optional integration check with Ollama running and qwen3:0.6b installed: `godot --headless -- --smoke --ai`. Check the AI count separately from the UI smoke result.

The simulation process communicates via newline-delimited JSON on private pipes. It advances at encounter boundaries. One bounded snapshot crosses the pipe per command, never per render frame. The save at `user://valley-1.json` is replaced at dawn, on request and on exit. It holds up to 30 resident slots, seven memories per resident and 36 news entries. A successor reuses the same slot. An optional catch-up on return simulates one round per 20 minutes away, capped at nine rounds and interrupted by petitions.

## Experiments and limits

Run `target/release/haven --experiment > bench/experiment.csv` for ten seeds, six treatments and 50 compressed years each. All runs use Instinct. The control works routinely. The intervention changes one initial resident's goal and the faith treatment also assigns a new creed. The first citizen starts at age 22. Attempts, failures and peak cash end at that individual's death. Followers and village metrics are measured at the end. The mortality lottery, permanent household slots and a four-person starting village limit what the results can establish. These are balancing probes, not evidence about real societies.

This build focuses on following residents and changing their next encounters. Villages share water but meetings are local. An heir is a replacement resident, without a family tree. Faith is affiliation, recruitment and patronage. Full doctrines, autonomous wars, procedural institutions, migration, embedded inference, audio and multi-save timelines are future work. The sim uses stylised accounting and scripted fallback strategies. A model cannot invent executable mechanics.
