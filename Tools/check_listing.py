"""Check App Store listing lengths in docs/appstore/listing.md. Run: python3 Tools/check_listing.py"""
import re, sys
text = open("docs/appstore/listing.md", encoding="utf-8").read()
limits = {"Name": 30, "Subtitle": 30, "Promotional text": 170, "Description": 4000, "Keywords": 100}
ok = True
for title, limit in limits.items():
    m = re.search(rf"^## {re.escape(title)}[^\n]*\n(.*?)(?=^## )", text, re.S | re.M)
    body = m.group(1).strip() if m else ""
    n = len(body)
    flag = "OK " if n <= limit else "TOO LONG"
    if n > limit: ok = False
    print(f"{flag} {title}: {n}/{limit}")
sys.exit(0 if ok else 1)
