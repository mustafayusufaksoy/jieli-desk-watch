# Security / Güvenlik

Please **do not open a public issue** for a security problem. Use a [private security advisory](https://github.com/mustafayusufaksoy/jieli-desk-watch/security/advisories/new) or a DM to [@codewandertech](https://x.com/codewandertech).

## What the program touches

- Reads the state files of caps-isik and the start of Claude Code's session logs, only to find the project folder name. It writes to neither.
- Shows the project folder name on the watch. Anyone near your desk can read it.
- The Bluetooth connection has no password. Anyone in range could connect to the watch while it is free.
- Goes online only through `gh`, and only if you list deploys in `yayinlar.txt`.

---

Güvenlik sorunu bulduysan herkese açık issue açma, yukarıdaki özel bildirimi ya da X mesajını kullan. Program Claude'un oturum kayıtlarını yalnızca okur ve proje klasörünün adını saatte gösterir. Saatin Bluetooth bağlantısında şifre yok.
