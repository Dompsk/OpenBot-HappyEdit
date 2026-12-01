# OpenBot-HappyEdit (OpenBotBar)

Native macOS Menu Bar companion app for **OpenBot**, styled with the **Obsidian Black Glass** aesthetic and **DropNotch** liquid spring animations inspired by [OCQuota](https://github.com/Dompsk/OCQuota).

ออกแบบมาเพื่อใช้แทน Dynamic Island ของ OpenBot (เพื่อไม่ให้ชนกับ **The Boring Notch**) โดยย้ายสถานะทั้งหมดมาไว้ที่แถบเมนูด้านบนแบบชี้เมาส์เพื่อเปิดดูได้ทันที

## ✨ Features

- **DropNotch Liquid Spring Unfurl:** ทรงหูเว้าแนบสนิทกับแถบเมนูด้านบน พร้อมอนิเมชั่น 2 จังหวะ (คลี่กล่อง + คลายเบลอเนื้อหา) และหดกลับอย่างนุ่มนวล
- **Obsidian Black Glass Theme:** โทนโมโนโครมสีเข้มโปร่งแสงสไตล์เดียวกับ OCQuota
- **Hover-to-Open & Click-to-Pin:** ชี้เมาส์ที่ `👀 OB` เพื่อดูทันที หรือคลิกเพื่อปักหมุดค้างไว้ (กด `Esc` หรือคลิกข้างนอกเพื่อปิด)
- **Compact / Expanded Mode:** ย่อ-ขยายขนาดการ์ดได้ด้วยปุ่มมุมขวาบน พร้อมจำค่าโหมดที่เลือกไว้
- **Read-Only Live Sync:** อ่านสถานะ Agent, โมเดล, ข้อความล่าสุด, Discord และ Mobile Host จาก `~/Library/Application Support/OpenBot/openbot.db` แบบ Read-Only ปลอดภัยไม่รบกวนการทำงานของ OpenBot

## 🛠 Requirements

- macOS 13.0+ (Apple Silicon / Intel)
- Swift Command Line Tools (`swiftc`)
- [OpenBot](https://openbot.run) Desktop App installed in `/Applications/OpenBot.app`

## 🚀 Build & Install

```bash
chmod +x build.sh

# Build, install to ~/Applications/OpenBotBar.app, and launch
./build.sh

# Or also register LaunchAgent to start automatically on login
./build.sh --autostart
```

## 💡 Disable OpenBot Dynamic Island (avoid Boring Notch overlap)

หากใช้ **The Boring Notch** ร่วมกับ OpenBot สามารถปิด Dynamic Island ของ OpenBot ได้ด้วยคำสั่งนี้แล้วรีสตาร์ท OpenBot:

```bash
python3 -c 'import json, os; p=os.path.expanduser("~/Library/Application Support/OpenBot/openbot-dynamic-island-preference-v1.json"); d=json.load(open(p)); d["enabled"]=False; d["idleVisible"]=False; json.dump(d, open(p,"w"))'
```
