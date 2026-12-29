# 🎙️ Live from Your Laptop
### AzuraCast Live Radio POC — simple overview

**What is this?**
A mini live radio station that runs on your Mac. You talk into your laptop, and your voice plays on an Android phone — live.

**How it works**

```text
[ Web DJ in Chrome on the Mac ]
              │  microphone + playlist decks
              ▼
[ Docker Desktop · AzuraCast ]
  Liquidsoap mixes the audio
  Icecast sends the live AAC stream
              │
              ▼
[ Serveo SSH tunnel ]
  Gives the local station a public HTTPS address
  (the address is printed when you start the script)
              │
              ▼
[ Android app · Media3 ExoPlayer ]
  Plays the live stream
```

In simple words:

1. **You speak** into the Web DJ page in Chrome.
2. **AzuraCast** (running in Docker on the Mac) mixes your voice and makes a live stream.
3. **Serveo** gives that local stream a public web address.
4. **The Android app** opens that address and plays your voice live.

---

## How to run it

```bash
cd /Users/ranjith/Developer/Azurecast_broadcast_testing
./start-poc.sh
```

The script prints two links in the terminal:

- a **Web DJ link** — open this in Chrome on the Mac;
- a **stream URL** — use this in the Android app.

Then:

1. Open the Web DJ link. On the first visit, click **Continue to Site** on the Serveo warning page.
2. Sign in, allow the microphone, and click **Start Streaming**.
3. Click the microphone icon so it turns red and the level meter moves when you speak.
4. Open the stream URL in the Android app.

To stop the tunnel: press **Ctrl+C** in the script window.
To stop the station:

```bash
docker compose down
```

> Station data is kept in Docker volumes. Never add `-v` to `docker compose down`.

---

## How to demo it in 30 seconds

- **Hook:** "This phone is about to play a radio station that only exists on my laptop."
- **Go live:** open Web DJ, click the mic icon, and speak.
- **Payoff:** play the stream on Android so everyone hears your voice.
- **Close:** "No studio, no transmitter. Just a laptop, a browser, and a phone."

---

## Good to know

- ✅ **Tested and working:** microphone → stream → Android.
- ⏹ **Currently stopped.** Run `./start-poc.sh` to start again.
- 🎵 When nobody is live, the stream plays AzuraCast's built-in fallback jingle. Your voice replaces it once you go live and enable the mic.
- 📡 **Serveo** keeps the stream address stable across restarts; the browser shows its free warning page once.
- 🛠️ Two fixes make it reliable: the Serveo tunnel (Cloudflare Quick Tunnel buffered live audio) and a Liquidsoap patch that removes the 30-second silence timeout.
- 🔐 No passwords are stored in this folder. The Serveo SSH key is at `~/.ssh/serveo_radio`.
- 📦 This is a proof of concept, not a production service. Android reference code is in `android/RadioPlayer.kt`.

For technical details and verification notes, see [`PROJECT_NOTES.md`](PROJECT_NOTES.md).
