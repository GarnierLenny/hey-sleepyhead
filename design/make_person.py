import json, os
os.chdir(os.path.dirname(os.path.abspath(__file__)) + "/project")

def board(title, bg, body):
    return f'''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>{title}</title>
<script src="./support.js"></script>
</head>
<body>
<x-dc>
<helmet>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Fredoka:wght@500..700&amp;display=swap">
<style>
body{{margin:0;background:{bg}}}
a{{color:#6A31E1}}a:hover{{color:#4E1DB8}}
</style>
</helmet>
{body}
</x-dc>
<script type="text/x-dc" data-dc-script data-props='{{"$preview":{{"width":390,"height":844}}}}'>
class Component extends DCLogic {{
  renderVals() {{ return {{}}; }}
}}
</script>
</body>
</html>
'''

# The diet: 4 sizes (34 display, 22 title, 17 body, 13 caption), 2 weights (600, 400). Violet only on the action.
SANS = "font-family: -apple-system, 'SF Pro Text', system-ui, sans-serif;"
FRED = "font-family: 'Fredoka', sans-serif; font-weight: 600;"
LIGHT = dict(ground="#FFFFFF", ink="#17132A", soft="rgba(23,19,42,0.62)", faint="rgba(23,19,42,0.38)", surface="#F6F3FA",
             warm="#FFF1E4", warmInk="#8A4B22", violet="#6A31E1", onViolet="#FFFFFF", line="rgba(23,19,42,0.08)")
DARK = dict(ground="#0E0B17", ink="#EDE9F7", soft="rgba(237,233,247,0.66)", faint="rgba(237,233,247,0.4)", surface="#1A1626",
            warm="#2A1D16", warmInk="#FFC9A3", violet="#8B6BFF", onViolet="#0E0B17", line="rgba(237,233,247,0.1)")

def shell(c, inner, pad="58px 20px 24px"):
    return f'<div style="width: 390px; height: 844px; box-sizing: border-box; background: {c["ground"]}; color: {c["ink"]}; {SANS} padding: {pad}; display: flex; flex-direction: column;">{inner}</div>'

ROOMS = [("#A39486", "#2E2824"), ("#C9946E", "#4A2F22"), ("#9C88B0", "#2C2340"), ("#B79C78", "#3A2F24"), ("#8FA0A8", "#27313A"),
         ("#C48B8B", "#432828"), ("#A7A08A", "#35322A")]
def face_svg(kind, w, h, x=0, y=0, stroke=3.4, crop=False):
    vb = "36 40 130 170" if crop else "0 0 200 260"
    eyes = {"sleepy": "M70 136 q12 11 24 0 M108 136 q12 11 24 0", "yawn": "M70 138 q12 8 24 0 M108 138 q12 8 24 0",
            "smile": "M74 132 q8 -8 16 0 M112 132 q8 -8 16 0", "squint": "M70 136 h22 M110 136 h22"}[kind]
    mouth = {"sleepy": '<ellipse cx="101" cy="180" rx="8" ry="10"></ellipse>', "yawn": '<ellipse cx="101" cy="182" rx="14" ry="18"></ellipse>',
             "smile": '<path d="M82 172 q19 18 38 0"></path>', "squint": '<path d="M88 180 q13 8 26 0"></path>'}[kind]
    return f'''<svg viewBox="{vb}" width="{w}" height="{h}" fill="none" stroke="#ffffff" stroke-opacity="0.9" stroke-width="{stroke}" stroke-linecap="round" aria-hidden="true" style="position: absolute; left: {x}px; top: {y}px;"><path d="M40 112 C46 52 154 48 162 108"></path><path d="M60 70 C72 58 80 64 86 54 M104 52 C112 62 124 58 132 66"></path><ellipse cx="101" cy="140" rx="62" ry="74"></ellipse><path d="{eyes}"></path>{mouth}<path d="M0 255 C40 226 160 226 200 255"></path></svg>'''
def room(i):
    a, b = ROOMS[i % len(ROOMS)]
    return f"background: linear-gradient(165deg, {a} 0%, {b} 100%);"

def avatar(size, kind="smile", i=1, ring=None):
    ring_css = f"box-shadow: 0 0 0 3px {ring[0]}, 0 0 0 6px {ring[1]};" if ring else ""
    return f'<div aria-label="Sam" style="position: relative; width: {size}px; height: {size}px; border-radius: 50%; overflow: hidden; flex-shrink: 0; {room(i)} {ring_css}">{face_svg(kind, size, size * 1.3, 0, -size * 0.27, stroke=4.2, crop=True)}</div>'

def tile(c, label, sub, kind, i, w=104, h=138, sealed=False):
    if sealed:
        return f'''<div style="width: {w}px; height: {h}px; border-radius: 20px; flex-shrink: 0; box-sizing: border-box; border: 2px dashed {c["faint"]}; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 6px; background: {c["surface"]};">
        <div style="font-size: 22px;">🤫</div><div style="font-size: 13px; font-weight: 600; color: {c["ink"]};">{label}</div><div style="font-size: 13px; color: {c["soft"]};">{sub}</div></div>'''
    return f'''<div style="position: relative; width: {w}px; height: {h}px; border-radius: 20px; overflow: hidden; flex-shrink: 0; {room(i)}">
      {face_svg(kind, w * 0.96, h * 0.96, w * 0.02, -h * 0.02, stroke=4)}
      <div style="position: absolute; left: 0; right: 0; bottom: 0; padding: 22px 10px 8px; background: linear-gradient(transparent, rgba(0,0,0,0.55)); color: #fff;">
        <div style="font-size: 13px; font-weight: 600;">{label}</div><div style="font-size: 13px; opacity: 0.85;">{sub}</div></div></div>'''

def header(c):
    gear = f'<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="{c["ink"]}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="12" cy="12" r="3"></circle><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"></path></svg>'
    return f'''<div style="display: flex; align-items: center; justify-content: space-between; height: 44px;">
    <div style="{FRED} font-size: 22px; letter-spacing: -0.01em; color: {c["ink"]};">hey sleepyhead</div>
    <button aria-label="Settings" style="width: 44px; height: 44px; border-radius: 22px; border: 0; background: {c["surface"]}; display: flex; align-items: center; justify-content: center; padding: 0;">{gear}</button>
  </div>'''

def sam_row(c, there, status_emoji, ring=None, kind="sleepy", i=1):
    return f'''<div style="display: flex; align-items: center; gap: 14px; margin-top: 24px;">
    {avatar(64, kind, i, ring)}
    <div><div style="font-size: 22px; font-weight: 600; letter-spacing: -0.01em;">Sam</div>
      <div style="font-size: 17px; color: {c["soft"]}; margin-top: 2px;">{there} {status_emoji}</div></div>
  </div>'''

def pill(c, text, icon="", primary=True, width="100%"):
    style = f"background: {c['violet']}; color: {c['onViolet']}; box-shadow: 0 8px 20px rgba(106,49,225,0.28), inset 0 1px 0 rgba(255,255,255,0.25);" if primary else f"background: {c['surface']}; color: {c['ink']};"
    return f'<button style="width: {width}; height: 56px; border-radius: 28px; border: 0; {style} font-size: 17px; font-weight: 600; {SANS} display: flex; align-items: center; justify-content: center; gap: 10px;">{icon}{text}</button>'
MIC = '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="9" y="3" width="6" height="11" rx="3"></rect><path d="M5 11a7 7 0 0 0 14 0"></path><path d="M12 18v3"></path></svg>'
VIDEO = '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="2" y="6" width="14" height="12" rx="3"></rect><path d="M16 10l6-3v10l-6-3z"></path></svg>'
KEYS = '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="2" y="6" width="20" height="12" rx="3"></rect><path d="M6 10h.01M10 10h.01M14 10h.01M18 10h.01M8 14h8"></path></svg>'
PLAY = '<svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M7 4.5v15a1 1 0 0 0 1.5.9l12-7.5a1 1 0 0 0 0-1.8l-12-7.5A1 1 0 0 0 7 4.5z"></path></svg>'
CHEV = lambda col: f'<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="{col}" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M9 5l7 7-7 7"></path></svg>'

def wall(c, tiles_html, title="Mornings"):
    return f'''<div style="margin-top: 32px;">
    <div style="display: flex; align-items: baseline; justify-content: space-between;"><span style="font-size: 22px; font-weight: 600; letter-spacing: -0.01em;">{title}</span><span style="font-size: 13px; font-weight: 600; color: {c["soft"]};">See all</span></div>
    <div style="display: flex; gap: 10px; margin: 12px -20px 0; padding: 0 20px; overflow: hidden;">{tiles_html}</div>
  </div>'''

def you_row(c, text, icon="🔒"):
    return f'''<div style="margin-top: auto; display: flex; align-items: center; gap: 12px; padding: 14px 16px; border-radius: 20px; background: {c["surface"]};">
    <span style="font-size: 17px;">{icon}</span>
    <div style="flex-grow: 1; font-size: 13px; line-height: 1.35; color: {c["soft"]};">{text}</div>
    {CHEV(c["faint"])}
  </div>'''

def home_tonight(c):
    tiles = tile(c, "Sat 28", "6:24", "smile", 0) + tile(c, "Fri 27", "6:11", "yawn", 1) + tile(c, "Thu 26", "6:18", "squint", 2) + tile(c, "Wed 25", "6:02", "smile", 3)
    return shell(c, f'''{header(c)}
  {sam_row(c, "2:31 a.m. there", "· asleep 😴")}
  <div style="{FRED} font-size: 34px; line-height: 1.05; letter-spacing: -0.015em; margin-top: 28px;">Wake Sam up.</div>
  <div style="font-size: 17px; line-height: 1.4; color: {c["soft"]}; margin-top: 8px;">Sam wakes between 6:00 and 6:30, their time. Nothing from you yet.</div>
  <div style="margin-top: 20px;">{pill(c, "Record Sam's alarm", MIC)}</div>
  <div style="text-align: center; margin-top: 12px; font-size: 13px; font-weight: 600; color: {c["soft"]};">or send a saved one · 4</div>
  {wall(c, tiles)}
  {you_row(c, '<span style="color: ' + c["ink"] + '; font-weight: 600;">Your alarm · tomorrow 6:00 to 6:30</span><br>Sam set it. You find out when it rings.')}''')

def home_set(c):
    tiles = tile(c, "Tomorrow", "6:26", "", 0, sealed=True) + tile(c, "Sat 28", "6:24", "smile", 0) + tile(c, "Fri 27", "6:11", "yawn", 1) + tile(c, "Thu 26", "6:18", "squint", 2)
    return shell(c, f'''{header(c)}
  {sam_row(c, "2:31 a.m. there", "· asleep 😴", ring=(c["ground"], c["violet"]))}
  <div style="{FRED} font-size: 34px; line-height: 1.05; letter-spacing: -0.015em; margin-top: 28px;">Sealed. 🤫</div>
  <div style="font-size: 17px; line-height: 1.4; color: {c["soft"]}; margin-top: 8px;">Your voice wakes Sam at 6:26 their time. That's in 3 h 55 min.</div>
  <div style="margin-top: 16px; padding: 14px 16px; border-radius: 20px; background: {c["warm"]};">
    <div style="font-size: 13px; font-weight: 600; color: {c["warmInk"]};">Sam has to type</div>
    <div style="font-size: 17px; font-weight: 600; margin-top: 2px;">Good morning sunshine ☀️</div>
  </div>
  <div style="margin-top: 12px; font-size: 13px; font-weight: 600; color: {c["soft"]}; text-align: center;">Change it</div>
  {wall(c, tiles)}
  {you_row(c, '<span style="color: ' + c["ink"] + '; font-weight: 600;">Your alarm · tomorrow 6:00 to 6:30</span><br>Sam set it. You find out when it rings.')}''')

NOT_SET = '<span style="color: INK; font-weight: 600;">' + "Sam's alarm · not set" + '</span><br>Record it tonight, or send a saved one.'

def home_morning(c):
    tiles = tile(c, "Sat 28", "6:24", "smile", 0) + tile(c, "Fri 27", "6:11", "yawn", 1) + tile(c, "Thu 26", "6:18", "squint", 2) + tile(c, "Wed 25", "6:02", "smile", 3)
    return shell(c, f'''{header(c)}
  {sam_row(c, "11:42 a.m. there", "· awake ☀️", kind="smile", i=1)}
  <div style="{FRED} font-size: 34px; line-height: 1.05; letter-spacing: -0.015em; margin-top: 28px;">Sam woke you at 6:12.</div>
  <div style="margin-top: 14px; display: flex; align-items: center; gap: 12px; padding: 10px 16px 10px 10px; border-radius: 28px; background: {c["warm"]}; width: fit-content;">
    <span style="width: 36px; height: 36px; border-radius: 18px; background: {c["ground"]}; color: {c["warmInk"]}; display: flex; align-items: center; justify-content: center;">{PLAY}</span>
    <span style="font-size: 17px; font-weight: 600; color: {c["warmInk"]};">Hear it again · 0:12</span>
  </div>
  <div style="margin-top: 20px;">{pill(c, "Reply to Sam", VIDEO)}</div>
  <div style="text-align: center; margin-top: 12px; font-size: 13px; color: {c["soft"]};">Only Sam sees it.</div>
  {wall(c, tiles)}
  {you_row(c, NOT_SET.replace("INK", c["ink"]), "🎙")}''')

def home_back(c):
    return shell(c, f'''{header(c)}
  {sam_row(c, "11:42 a.m. there", "· waiting 👀", ring=(c["ground"], c["violet"]), kind="squint", i=1)}
  <div style="{FRED} font-size: 34px; line-height: 1.05; letter-spacing: -0.015em; margin-top: 28px;">Sam isn't done with you.</div>
  <div style="font-size: 17px; line-height: 1.4; color: {c["soft"]}; margin-top: 8px;">It rings again at 6:15, and every 3 minutes, until you type:</div>
  <div style="margin-top: 16px; padding: 20px; border-radius: 24px; background: {c["warm"]}; text-align: center;">
    <div style="{FRED} font-size: 34px; line-height: 1.1; color: {c["ink"]};">Good morning sunshine ☀️</div>
    <div style="font-size: 13px; color: {c["warmInk"]}; margin-top: 8px;">4 rings left · emojis count</div>
  </div>
  <div style="margin-top: 20px;">{pill(c, "Type it and end it", KEYS)}</div>
  <div style="text-align: center; margin-top: 12px; font-size: 13px; color: {c["soft"]};">The camera films you typing. You choose if Sam sees it.</div>''')

def wall_page(c):
    items = [("Tomorrow", "6:26", "", 0, True), ("Sat 28", "6:24", "smile", 0, False), ("Fri 27", "6:11", "yawn", 1, False), ("Thu 26", "6:18", "squint", 2, False),
             ("Wed 25", "6:02", "smile", 3, False), ("Tue 24", "6:21", "yawn", 4, False), ("Mon 23", "6:09", "sleepy", 5, False),
             ("Sat 21", "9:12", "smile", 6, False), ("Fri 20", "6:14", "squint", 0, False), ("Thu 19", "6:27", "yawn", 2, False)]
    grid = "".join(tile(c, a, b, k, i, w=110, h=146, sealed=s) for a, b, k, i, s in items[:9])
    back = f'<button aria-label="Back" style="width: 44px; height: 44px; border-radius: 22px; border: 0; background: {c["surface"]}; display: flex; align-items: center; justify-content: center;"><svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="{c["ink"]}" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"><path d="M15 5l-7 7 7 7"></path></svg></button>'
    return shell(c, f'''<div style="display: flex; align-items: center; justify-content: space-between; height: 44px;">{back}<div style="width: 44px;"></div></div>
  <div style="{FRED} font-size: 34px; line-height: 1.05; letter-spacing: -0.015em; margin-top: 12px;">Mornings with Sam</div>
  <div style="font-size: 17px; color: {c["soft"]}; margin-top: 6px;">8 mornings · Sam's fastest: 6:02</div>
  <div style="display: grid; grid-template-columns: repeat(3, 110px); justify-content: space-between; gap: 12px 0; margin-top: 20px;">{grid}</div>''')

def sent_peak(c):
    bubble = f'<div style="position: absolute; right: -18px; top: 6px; display: flex; align-items: center; gap: 3px; height: 40px; padding: 0 12px; border-radius: 20px; background: {c["ground"]}; box-shadow: 0 8px 20px rgba(23,19,42,0.18);">' + "".join(f'<span style="width: 3px; height: {h}px; border-radius: 2px; background: {c["violet"]};"></span>' for h in [8, 16, 22, 12, 18, 10]) + '</div>'
    return shell(c, f'''<div style="flex-grow: 1; display: flex; flex-direction: column; align-items: center; justify-content: center; text-align: center;">
    <div style="position: relative;">
      <div style="position: absolute; inset: -36px; border-radius: 50%; background: radial-gradient(circle, rgba(106,49,225,0.28), transparent 68%);"></div>
      {avatar(132, "sleepy", 1, ring=(c["ground"], c["violet"]))}
      {bubble}
      <div style="position: absolute; left: -10px; bottom: -4px; font-size: 34px;">🤫</div>
    </div>
    <div style="{FRED} font-size: 34px; line-height: 1.05; letter-spacing: -0.015em; margin-top: 36px;">Sealed until 6:26.</div>
    <div style="font-size: 17px; color: {c["soft"]}; margin-top: 8px;">Sam has no idea.</div>
    <div style="margin-top: 20px; padding: 10px 16px; border-radius: 20px; background: {c["warm"]}; font-size: 13px; font-weight: 600; color: {c["warmInk"]};">To stop it: “Good morning sunshine ☀️”</div>
  </div>
  {pill(c, "Done")}
  <div style="text-align: center; margin-top: 12px; font-size: 13px; color: {c["soft"]};">Saved, to send again another night.</div>''')

def reply_arrives():
    return f'''<div style="width: 390px; height: 844px; position: relative; overflow: hidden; {room(1)} {SANS} color: #fff;">
  {face_svg("smile", 380, 494, 5, 110, stroke=4)}
  <div style="position: absolute; inset: 0; background: linear-gradient(rgba(0,0,0,0.45), transparent 30%, transparent 55%, rgba(0,0,0,0.65));"></div>
  <div style="position: absolute; left: 20px; right: 20px; top: 64px; display: flex; align-items: center; gap: 12px;">
    <button aria-label="Close" style="width: 44px; height: 44px; border-radius: 22px; border: 0; background: rgba(255,255,255,0.2); display: flex; align-items: center; justify-content: center;"><svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="2.6" stroke-linecap="round"><path d="M6 6l12 12M18 6L6 18"></path></svg></button>
    <div><div style="{FRED} font-size: 22px;">Sam is up ☀️</div><div style="font-size: 13px; opacity: 0.85;">6:24 their time · typed it in 41 s</div></div>
  </div>
  <div style="position: absolute; left: 20px; right: 20px; top: 590px; {FRED} font-size: 34px; line-height: 1.1; text-shadow: 0 2px 12px rgba(0,0,0,0.6);">Good morning<br>sunshin ☀️</div>
  <div style="position: absolute; left: 20px; right: 20px; bottom: 34px;">
    <div style="display: flex; gap: 10px;">
      <button style="flex: 1; height: 48px; border-radius: 24px; border: 0; background: rgba(255,255,255,0.2); color: #fff; font-size: 17px; font-weight: 600; {SANS}">Save</button>
      <button style="flex: 1; height: 48px; border-radius: 24px; border: 0; background: rgba(255,255,255,0.2); color: #fff; font-size: 17px; font-weight: 600; {SANS}">Share</button>
    </div>
    <button style="margin-top: 10px; width: 100%; height: 56px; border-radius: 28px; border: 0; background: #ffffff; color: #17132A; font-size: 17px; font-weight: 600; {SANS} display: flex; align-items: center; justify-content: center; gap: 10px;">{MIC}Your turn: wake Sam tomorrow</button>
  </div>
</div>'''

boards = {
  "PFHome.dc.html": ("Home · Sam first", home_tonight(LIGHT), "1 · Tonight: wake Sam up"),
  "PFSet.dc.html": ("Home · sealed", home_set(LIGHT), "2 · Sent: sealed"),
  "PFMorning.dc.html": ("Home · morning", home_morning(LIGHT), "3 · Your morning: Sam woke you"),
  "PFBack.dc.html": ("Home · it comes back", home_back(LIGHT), "4 · You pressed Stop"),
  "PFWall.dc.html": ("Mornings with Sam", wall_page(LIGHT), "5 · The wall of mornings"),
  "PFSent.dc.html": ("Sealed", sent_peak(LIGHT), "6 · The peak after Send"),
  "PFReply.dc.html": ("Sam is up", reply_arrives(), "7 · The peak: their reply"),
  "PFNight.dc.html": ("Home · at night", home_set(DARK), "8 · At night (dark)"),
}
pos = {"PFHome": (0, 0), "PFSet": (470, 0), "PFMorning": (940, 0), "PFBack": (1410, 0),
       "PFWall": (0, 1200), "PFSent": (470, 1200), "PFReply": (940, 1200), "PFNight": (1410, 1200)}
d = json.load(open("canvas.json"))
if not any(p["id"] == "person" for p in d["pages"]):
    d["pages"].append({"id": "person", "name": "Sam first"})
d["launch"] = {"view": "canvas", "page": "person"}
for name, (title, body, label) in boards.items():
    bg = "#0E0B17" if name == "PFNight.dc.html" else "#ffffff"
    open(name, "w").write(board(title, bg, body))
    x, y = pos[name.replace(".dc.html", "")]
    d["boards"][name] = {"x": x, "y": y, "w": 390, "h": 844, "title": label, "page": "person"}
    if name not in d["order"]: d["order"].append(name)
d["notes"].update({
  "ptitle1": {"x": 0, "y": -300, "text": "Home leads with Sam", "kind": "title1", "maxW": 1800, "page": "person"},
  "ptitle2": {"x": 0, "y": 960, "text": "The mornings, and the two peaks", "kind": "title1", "maxW": 1800, "page": "person"},
  "pwhy": {"x": 1880, "y": 0, "w": 390, "page": "person", "fill": "purple",
    "text": "Why: the app was a scheduler with no one in it. Now Sam is the first thing you see: a face (the latest reply's first frame, an initial before the first one) and Sam's time, live (\"2:31 a.m. there, asleep\"). One sentence says where things stand, one button says what to do. Below, the mornings you've had together. Your own range folds into one quiet row; the day-by-day screen stays one tap away."},
  "pdiet": {"x": 1880, "y": 420, "w": 390, "page": "person", "fill": "orange",
    "text": "The diet. Four sizes: 34 (Fredoka, one per screen), 22, 17, 13. Two weights: 600 and 400. Violet only on the one action and Sam's ring when your voice is waiting. A warm peach for the feelings: the sentence, \"hear it again\". No uppercase labels, no boxes in boxes, no rule under every screen. Faces here are line-drawn stand-ins for real reply frames."},
  "ppeaks": {"x": 1880, "y": 1200, "w": 390, "page": "person", "fill": "purple",
    "text": "The two peaks. After Send: your voice lands on Sam's face, \"Sealed until 6:26.\", the sentence, Done. No permission card there any more (asks move to the quiet row on Home). Their reply arrives full screen: their face, \"Sam is up ☀️\", what they typed with the typo, Save, Share, and your turn."},
  "plater": {"x": 1880, "y": 1600, "w": 390, "page": "person", "fill": "gray",
    "text": "Unchanged: the record sheet, your mornings day by day, the typing screen. They get the same diet (sizes, colour, no uppercase labels) when built."},
})
json.dump(d, open("canvas.json", "w"), indent=1)
print("boards:", ", ".join(boards))
