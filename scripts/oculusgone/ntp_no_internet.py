#!/usr/bin/env python3
"""Oculus Browser start page: drop the "No Internet" box.

The start page's recommendation section loads from graph.oculus.com with the Meta
login token. With no account and Meta blocked, that request always fails and the page
shows "No Internet", although the network is fine. This blanks the failed section
instead. Same-length byte swap in resources.pak, so no offsets move.

Usage: ntp_no_internet.py <resources.pak>   (exit 0 = patched or already patched)
"""
import sys

OLD = (b'"failed"===this.state.loading_state?a.UI.createElement("div",{class:c.section},'
       b'a.UI.createElement(l.NTPNoInternetShelf,null)):')
NEW = b'"failed"===this.state.loading_state?a.UI.createElement("div",{class:c.section})'
NEW = NEW + b' ' * (len(OLD) - len(NEW) - 1) + b':'
assert len(NEW) == len(OLD)

p = sys.argv[1]
data = open(p, 'rb').read()
if data.count(NEW) == 1 and OLD not in data:
    print("[*] start page already patched")
    sys.exit(0)
if data.count(OLD) != 1:
    sys.exit("start page pattern found %d times, expected 1; leaving resources.pak alone" % data.count(OLD))
open(p, 'wb').write(data.replace(OLD, NEW))
print('[*] start page: "No Internet" box removed')
