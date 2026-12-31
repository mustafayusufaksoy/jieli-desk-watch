# jieli-desk-watch

**Turns a cheap JieLi smartwatch into a tiny desk display for Claude Code.** It shows which project is running, when Claude needs you and when it's done. There is no SDK for this watch that I could find, so the Mac draws a new watch face and sends it over Bluetooth every time something changes.

*Ucuz bir JieLi akıllı saatini Claude Code için masa ekranına çevirir. [Türkçesi aşağıda](#türkçe).*

[![test](https://github.com/mustafayusufaksoy/jieli-desk-watch/actions/workflows/test.yml/badge.svg)](https://github.com/mustafayusufaksoy/jieli-desk-watch/actions/workflows/test.yml)
[![MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
![macOS](https://img.shields.io/badge/macOS-26-111827?logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-CoreBluetooth-F05138?logo=swift&logoColor=white)
![Python](https://img.shields.io/badge/Python-numpy%20%2B%20Pillow-3776AB?logo=python&logoColor=white)
[![help wanted](https://img.shields.io/badge/help%20wanted-custom%20firmware-d97757)](docs/HARDWARE.md)

<p align="center">
  <img src="assets/faces.png" alt="Four round watch faces: working in blue, needs you in amber, done in green, deploy failed in red" width="100%">
</p>

## 🙏 Help wanted: running my own code on it

Right now I can only send watch faces. I'd love to run real code on the watch, but I have no firmware file and no SDK. If you have dumped or flashed a JieLi watch, please read [what I know so far](docs/HARDWARE.md) and [open an issue](https://github.com/mustafayusufaksoy/jieli-desk-watch/issues). Small hints help too.

## ✅ What works

| | Havit M9030 Ultra (`AM13P`, firmware 0.0.3) |
|---|---|
| Status face: working, needs you, done, deploying, deploy failed | ✅ about 2 seconds per update |
| Buttons on the watch's music screen: volume, next, previous | ✅ |
| Play button brings Claude to the front, or opens the deploy page | ✅ |
| Your own faces with clock, date, steps, battery and moving hands | ✅ |
| Notifications | ✅ off by default, [see why](docs/PROTOCOL.md#commands) |
| Custom firmware | ❌ [help wanted](docs/HARDWARE.md) |

This is the only watch I have. If you try another one, please open a [device report](https://github.com/mustafayusufaksoy/jieli-desk-watch/issues/new?template=device-report.yml), whether it works or not.

> [!WARNING]
> This writes to your watch. Every update replaces the custom face you had installed from the phone app, and I can't promise it is safe on other models. Updates are limited to one every 15 seconds to go easy on the watch's memory.

## ⚙️ How it works

1. [caps-isik](https://github.com/mustafayusufaksoy/caps-isik), my other project, uses Claude Code hooks to write each session's state to a small file.
2. `saat-masa` reads those files and picks the most urgent one: needs you, deploy failed, done, deploying, working.
3. `terminal.py` draws it and compiles it into the watch's own face format.
4. `saat-masa` uploads the file over Bluetooth.

The first version took 17 seconds, connecting included. Sending less fixed it: no clock digits, no animation, only the part of the screen that has text. About 140 KB became 5 to 9 KB. The [protocol and file format](docs/PROTOCOL.md) are written down in English.

## 🛠️ Install

You need a Mac, the Xcode Command Line Tools (`xcode-select --install`), Claude Code and [caps-isik](https://github.com/mustafayusufaksoy/caps-isik) with its hooks added.

1. Get the code and the two Python packages. The app uses the system Python, so install them there:

   ```bash
   git clone https://github.com/mustafayusufaksoy/jieli-desk-watch.git
   cd jieli-desk-watch
   /usr/bin/python3 -m pip install --user numpy pillow
   ```

2. Build:

   ```bash
   ./build.sh
   ```

3. Disconnect the watch from your phone. It talks to one device at a time.
4. Start it and allow Bluetooth when macOS asks:

   ```bash
   open araclar/saat-masa.app --args ~/Library/Logs/saat-masa.log
   ```

To stop it: `pkill -x saat-masa`. Keep the app inside the `araclar` folder, it looks for `kadranlar/terminal.py` next to it.

**Deploys (optional):** with [`gh`](https://cli.github.com) signed in, copy [yayinlar.example.txt](yayinlar.example.txt) to `~/Library/Application Support/saat-masa/yayinlar.txt` and list your GitHub Actions workflows. They are only read, never started.

**Try it without a watch:** `./araclar/saat-masa.app/Contents/MacOS/saat-masa --kuru 20` prints what it would send for 20 seconds.

## 🎨 Make your own face

```bash
cd kadranlar
python3 yorunge.py     # draws the planets face: yorunge.bin and a preview, onizleme.png
cd ..
open araclar/saat-kadran.app --args "$PWD/kadranlar/yorunge.bin" - /tmp/face.log
cat /tmp/face.log      # YÜKLENDİ means uploaded
```

Quit `saat-masa` first, two programs can't use the watch at once.

| Planets | Dashboard drafts |
|---|---|
| <img src="assets/orbit.png" alt="Two watch faces with planets as clock hands" width="400"> | <img src="assets/dashboards.png" alt="Three dashboard designs in three states" width="300"> |

## 🔧 Troubleshooting

| What you see | Why | What to do |
|---|---|---|
| Log stays on `saat aranıyor` (looking for the watch) | It is connected to the phone, or has another name | Turn off Bluetooth on the phone. For another model, change `saatAdi` in `masa.swift` |
| `Bluetooth hazır değil` (Bluetooth not ready) | Bluetooth is off or not allowed | System Settings → Privacy & Security → Bluetooth |
| No question about Bluetooth, app just quits | The binary was started directly | Start it with `open`, as above |
| `kadran çizilemedi` (could not draw the face) | numpy or Pillow is missing in the system Python | Repeat step 1 |
| Always "ready" | caps-isik hooks are not installed | Check that `~/Library/Application Support/caps-isik/sessions` has files while Claude works |

## 📖 Reading the code

Names and comments are in Turkish, because that's how I started. The ones you need: `saat` watch, `masa` desk, `kadran` watch face, `durum` state, `yayın` deploy, `tuş` button, `paket` packet, `parça` chunk, `kuru` dry run. Issues and pull requests in English are welcome.

| File | What it does |
|---|---|
| `araclar/masa.swift` | The app: reads states, talks to the watch |
| `araclar/kadran.swift` | Uploads one face file |
| `kadranlar/derle.py` | Watch face compiler and parser |
| `kadranlar/terminal.py` | Draws the status face |
| `kadranlar/pano.py`, `yorunge.py` | Dashboard drafts and the planets face |
| `test.sh` | Tests, no watch needed |

## 🤝 Thanks

I didn't figure this watch out from zero. These projects documented close relatives of it:

- [dsmart-r18-sma-protocol](https://github.com/bdrtr/dsmart-r18-sma-protocol) (MIT): the SMA Bluetooth protocol
- [Fogg](https://github.com/MiguelDLM/Fogg) and [g6-watchface](https://github.com/naaando/g6-watchface): notes and tools for the watch face format. They have no license, so no code from them is included here. `derle.py` is my own, written after reading how their tools handle the format

[Claude Code](https://claude.com/claude-code) wrote most of the code with me.

Not affiliated with Havit, JieLi, SMA or Anthropic.

## 📄 License

[MIT](LICENSE)

## Türkçe

**Ucuz bir JieLi akıllı saatini Claude Code için masa ekranına çevirir.** Hangi projenin çalıştığını, Claude'un seni ne zaman beklediğini ve işin bittiğini gösterir. Bu saat için bir SDK bulamadım, o yüzden bir şey değiştikçe Mac yeni bir kadran çizip Bluetooth'la gönderiyor. Bir güncelleme yaklaşık 2 saniye sürüyor.

**Yardım arıyorum:** Şu an yalnız kadran gönderebiliyorum, saatte kendi kodumu çalıştırmak istiyorum. Elimde yazılım dosyası da SDK da yok. Daha önce JieLi çipli bir saatin yazılımını okuduysan ya da değiştirdiysen [bildiklerime](docs/HARDWARE.md) bakıp [issue aç](https://github.com/mustafayusufaksoy/jieli-desk-watch/issues), Türkçe yazabilirsin.

**Kurulum:** Önce [caps-isik](https://github.com/mustafayusufaksoy/caps-isik) kurulu olmalı, Claude'un durumunu oradan okuyor. Sonra:

```bash
git clone https://github.com/mustafayusufaksoy/jieli-desk-watch.git
cd jieli-desk-watch
/usr/bin/python3 -m pip install --user numpy pillow
./build.sh
open araclar/saat-masa.app --args ~/Library/Logs/saat-masa.log
```

Başlatmadan önce saati telefondan kopar, aynı anda tek cihaza bağlanıyor. Durdurmak için `pkill -x saat-masa` yaz.

**Dikkat:** Program saate yazar ve telefondan yüklediğin özel kadranın yerine geçer. Yalnız Havit M9030 Ultra'da (yazılım 0.0.3) denendi. Başka bir saatte denersen [cihaz raporu](https://github.com/mustafayusufaksoy/jieli-desk-watch/issues/new?template=device-report.yml) aç.
