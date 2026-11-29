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

FRED = "font-family: 'Fredoka', sans-serif; font-weight: 600;"
SANS = "font-family: -apple-system, 'SF Pro Text', system-ui, sans-serif;"
SHELL = f"width: 390px; height: 844px; box-sizing: border-box; color: #17132A; {SANS} display: flex; flex-direction: column;"
LABEL = "font-size: 12px; font-weight: 700; letter-spacing: 0.06em; text-transform: uppercase; color: #625C7A;"
CARD = "border-radius: 26px; border: 1px solid #E7DFFB; background: #ffffff; padding: 16px 18px 18px;"
PILL = f"height: 48px; border-radius: 24px; border: 0; font-size: 16px; font-weight: 700; {SANS} display: flex; align-items: center; justify-content: center; gap: 8px;"
VPILL = PILL + " background: #6A31E1; color: #ffffff; box-shadow: 0 6px 14px rgba(106,49,225,0.22);"
SPILL = PILL + " background: #F5F0FD; color: #5B24CF;"
TO = '<span style="font-family: -apple-system, system-ui, sans-serif; font-weight: 300; font-size: 0.5em; color: #B5ADCB; margin: 0 6px; vertical-align: 0.25em;">to</span>'

ICON = {
  "mic": '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="9" y="3" width="6" height="11" rx="3"></rect><path d="M5 11a7 7 0 0 0 14 0"></path><path d="M12 18v3"></path></svg>',
  "video": '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="2" y="6" width="14" height="12" rx="3"></rect><path d="M16 10l6-3v10l-6-3z"></path></svg>',
  "keys": '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="2" y="6" width="20" height="12" rx="3"></rect><path d="M6 10h.01M10 10h.01M14 10h.01M18 10h.01M8 14h8"></path></svg>',
  "play": '<svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M7 4.5v15a1 1 0 0 0 1.5.9l12-7.5a1 1 0 0 0 0-1.8l-12-7.5A1 1 0 0 0 7 4.5z"></path></svg>',
  "lock": '<svg width="12" height="12" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M7 10V7a5 5 0 0 1 10 0v3h1a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2v-8a2 2 0 0 1 2-2h1zm2 0h6V7a3 3 0 0 0-6 0v3z"></path></svg>',
  "check": '<svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"></path></svg>',
  "chev": '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="#625C7A" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M9 5l7 7-7 7"></path></svg>',
  "back": '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="#17132A" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M15 5l-7 7 7 7"></path></svg>',
  "x": '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="#17132A" stroke-width="2.6" stroke-linecap="round" aria-hidden="true"><path d="M6 6l12 12M18 6L6 18"></path></svg>',
  "gear": '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="#17132A" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="12" cy="12" r="3"></circle><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"></path></svg>',
}
def round_btn(icon, label, bg="#F5F0FD"):
    return f'<button aria-label="{label}" style="width: 44px; height: 44px; border-radius: 22px; border: 0; background: {bg}; display: flex; align-items: center; justify-content: center; padding: 0; flex-shrink: 0;">{ICON[icon]}</button>'
def tag(text, icon=None, fg="#5B24CF", bg="#F5F0FD"):
    return f'<span style="display: inline-flex; align-items: center; gap: 5px; height: 26px; padding: 0 10px; border-radius: 13px; background: {bg}; color: {fg}; font-size: 12px; font-weight: 700; white-space: nowrap;">{ICON[icon] if icon else ""}{text}</span>'
def bars(hs, color="#6A31E1", w=3):
    return "".join(f'<div style="width: {w}px; border-radius: 2px; background: {color}; height: {h}px; flex-shrink: 0;"></div>' for h in hs)
def days(on, size=24):
    letters = "MTWTFSS"
    out = []
    for i, l in enumerate(letters):
        a = i in on
        out.append(f'<span style="width: {size}px; height: {size}px; border-radius: {size//2}px; display: inline-flex; align-items: center; justify-content: center; font-size: 11px; font-weight: 700; background: {"#6A31E1" if a else "#F5F0FD"}; color: {"#ffffff" if a else "#B5ADCB"};">{l}</span>')
    return f'<span style="display: inline-flex; gap: 4px;" aria-label="Days">{"".join(out)}</span>'
def chip(text, selected=False):
    return f'<span style="display: inline-flex; align-items: center; height: 34px; padding: 0 12px; border-radius: 17px; font-size: 14px; font-weight: 600; white-space: nowrap; flex-shrink: 0; {"background: #6A31E1; color: #ffffff;" if selected else "background: #ffffff; color: #17132A; border: 1px solid #E7DFFB;"}">{text}</span>'

def wordmark_bar():
    return f'''<div style="display: flex; align-items: center; justify-content: space-between; height: 44px;">
    <div style="{FRED} font-size: 23px; letter-spacing: -0.01em; color: #6A31E1;">hey sleepyhead</div>
    {round_btn("gear", "Settings")}
  </div>'''
def nav(title, left="back"):
    return f'''<div style="display: flex; align-items: center; justify-content: space-between; height: 44px;">
    {round_btn(left, "Back")}
    <div style="font-size: 17px; font-weight: 700;">{title}</div>
    <div style="width: 44px;"></div>
  </div>'''

# ---------------- Home: two doors
def you_door(state):
    if state == "tonight":
        body = f'''<div style="display: flex; align-items: center; justify-content: space-between;"><span style="{LABEL}">You · wake me between</span>{ICON["chev"]}</div>
    <div style="{FRED} font-size: 50px; line-height: 1; letter-spacing: -0.02em; margin-top: 10px;">6:00{TO}6:30</div>
    <div style="display: flex; align-items: center; justify-content: space-between; margin-top: 12px;">
      <span style="font-size: 14px; color: #4A4462;">Tomorrow, Monday</span>{tag("Sam set it", "lock")}
    </div>
    <div style="margin-top: 12px; padding-top: 12px; border-top: 1px solid #F0EBFA;">{days({0,1,2,3,4,5})}</div>'''
        return f'<div style="{CARD} margin-top: 14px;">{body}</div>'
    if state == "morning":
        return f'''<div style="{CARD} margin-top: 14px; background: #F5F0FD; border-color: #F5F0FD;">
    <div style="display: flex; align-items: center; justify-content: space-between;"><span style="{LABEL}">You · this morning</span>{ICON["chev"]}</div>
    <div style="display: flex; align-items: center; gap: 12px; margin-top: 10px;">
      <span style="{FRED} font-size: 50px; line-height: 1; letter-spacing: -0.02em;">6:12</span>
      <span style="font-size: 14px; line-height: 1.3; color: #4A4462;">Sam woke you.<br>You typed it at 6:15.</span>
      <button aria-label="Hear it again" style="margin-left: auto; width: 44px; height: 44px; border-radius: 22px; border: 0; background: #ffffff; color: #5B24CF; display: flex; align-items: center; justify-content: center;">{ICON["play"]}</button>
    </div>
    <button style="{VPILL} width: 100%; margin-top: 14px;">{ICON["video"]}Reply to Sam</button>
  </div>'''

def sam_door(state):
    if state == "notset":
        status = f'''<div style="display: flex; gap: 10px; margin-top: 14px;">
      <button style="{VPILL} flex: 1.3;">{ICON["mic"]}Record</button>
      <button style="{SPILL} flex: 1;">Saved · 4</button>
    </div>'''
        top = tag("Not set", None, "#625C7A", "#F0EBFA")
    else:
        status = f'''<div style="margin-top: 12px; padding: 10px 12px; border-radius: 16px; background: #F5F0FD;">
      <div style="display: flex; align-items: center; gap: 8px; color: #5B24CF; font-size: 14px; font-weight: 700;">{ICON["play"]}Rings at 6:23 with your voice</div>
      <div style="margin-top: 4px; font-size: 13px; color: #4A4462;">Type it: “Good morning sunshine ☀️”</div>
    </div>'''
        top = tag("Set", "check")
    return f'''<div style="{CARD} margin-top: 12px;">
    <div style="display: flex; align-items: center; justify-content: space-between;"><span style="{LABEL}">Sam · wakes between</span>{ICON["chev"]}</div>
    <div style="{FRED} font-size: 50px; line-height: 1; letter-spacing: -0.02em; margin-top: 10px;">6:00{TO}6:30</div>
    <div style="display: flex; align-items: center; justify-content: space-between; margin-top: 12px;">
      <span style="font-size: 14px; line-height: 1.3; color: #4A4462;">Monday, their time<br><span style="color: #625C7A;">1:30 to 2:00 for you</span></span>{top}
    </div>
    {status}
  </div>'''

def reply_strip(show):
    if not show:
        return '<p style="margin: auto 0 0; text-align: center; font-size: 14px; color: #625C7A;">Sam\'s replies show up here.</p>'
    return f'''<button style="margin-top: auto; display: flex; align-items: center; gap: 14px; padding: 10px; border-radius: 22px; border: 1px solid #E7DFFB; background: #ffffff; {SANS} text-align: left;">
    <div style="width: 52px; height: 68px; border-radius: 12px; background: linear-gradient(170deg, #A39486 0%, #6E6158 45%, #2E2824 100%); flex-shrink: 0;"></div>
    <div style="flex-grow: 1;"><div style="font-size: 15px; font-weight: 700; color: #17132A;">Sam woke up to you</div><div style="font-size: 13px; color: #625C7A; margin-top: 2px;">Yesterday, 6:24 their time</div></div>
    <span style="width: 40px; height: 40px; border-radius: 20px; background: #F5F0FD; color: #5B24CF; display: flex; align-items: center; justify-content: center;">{ICON["play"]}</span>
  </button>'''

def home(line, you, sam, reply):
    return f'''<div style="{SHELL} background: #ffffff; padding: 58px 20px 28px;">
  {wordmark_bar()}
  <div style="margin-top: 14px; font-size: 17px; font-weight: 600; color: #625C7A;">{line}</div>
  {you_door(you)}
  {sam_door(sam)}
  {reply_strip(reply)}
</div>'''

# ---------------- Your side: a range per day
WEEK = [("Monday", "6:00", "6:30", True), ("Tuesday", "6:00", "6:30", True), ("Wednesday", "6:00", "6:30", True),
        ("Thursday", "6:00", "6:30", True), ("Friday", "6:00", "6:30", True), ("Saturday", "9:00", "9:45", True),
        ("Sunday", "", "", False)]
def toggle(on):
    return f'<span style="width: 51px; height: 31px; border-radius: 16px; background: {"#6A31E1" if on else "#E9E5F2"}; position: relative; flex-shrink: 0;"><span style="position: absolute; top: 2px; {"right" if on else "left"}: 2px; width: 27px; height: 27px; border-radius: 14px; background: #ffffff; box-shadow: 0 2px 4px rgba(0,0,0,0.2);"></span></span>'
def week_rows(highlight=None):
    rows = []
    for i, (d, a, b, on) in enumerate(WEEK):
        time = f'<span style="{FRED} font-size: 26px; letter-spacing: -0.01em; color: {"#17132A" if on else "#C9C2DB"};">{a}{TO}{b}</span>' if on else f'<span style="{FRED} font-size: 26px; color: #C9C2DB;">Off</span>'
        hl = "background: #F5F0FD;" if highlight == i else ""
        rows.append(f'''<div style="display: flex; align-items: center; gap: 12px; padding: 10px 14px; {hl} {"border-top: 1px solid #F0EBFA;" if i else ""}">
      <div style="flex-grow: 1;"><div style="font-size: 13px; font-weight: 600; color: #625C7A;">{d}</div>{time}</div>
      {toggle(on)}
    </div>''')
    return f'<div style="margin-top: 14px; border-radius: 22px; border: 1px solid #E7DFFB; overflow: hidden;">{"".join(rows)}</div>'

you_side = f'''<div style="{SHELL} background: #ffffff; padding: 58px 20px 24px;">
  {nav("Your mornings")}
  <h1 style="margin: 16px 0 0; {FRED} font-size: 30px; line-height: 1.05; letter-spacing: -0.01em;">Wake me between…</h1>
  <p style="margin: 6px 0 0; font-size: 15px; line-height: 1.4; color: #625C7A;">Sam picks the exact minute. You never know which.</p>
  {week_rows()}
  <p style="margin: 12px 4px 0; font-size: 13px; line-height: 1.4; color: #625C7A;">On a day that's off, nothing rings, not even your backup.</p>
</div>'''

def wheel(col, sel):
    items = []
    for k, v in enumerate(col):
        dist = abs(k - sel)
        op = [1, 0.45, 0.22, 0.1][min(dist, 3)]
        items.append(f'<div style="height: 34px; line-height: 34px; text-align: center; font-size: {22 if dist == 0 else 20}px; color: rgba(23,19,42,{op}); font-variant-numeric: tabular-nums;">{v}</div>')
    return f'<div style="width: 70px;">{"".join(items)}</div>'
day_sheet = f'''<div style="width: 390px; height: 844px; box-sizing: border-box; background: #3C3650; {SANS} color: #17132A; padding-top: 300px;">
  <div style="height: 544px; box-sizing: border-box; background: #ffffff; border-radius: 32px 32px 0 0; padding: 8px 20px 28px; display: flex; flex-direction: column;">
    <div style="width: 36px; height: 5px; border-radius: 3px; background: #D9D4E6; align-self: center;"></div>
    <div style="display: flex; align-items: center; justify-content: space-between; height: 44px; margin-top: 6px;">
      <button style="height: 44px; padding: 0; border: 0; background: transparent; color: #5B24CF; font-size: 17px; {SANS}">Cancel</button>
      <div style="font-size: 17px; font-weight: 700;">Monday</div>
      <button style="height: 44px; padding: 0; border: 0; background: transparent; color: #5B24CF; font-size: 17px; font-weight: 700; {SANS}">Done</button>
    </div>
    <div style="display: grid; grid-template-columns: 1fr 1fr; gap: 10px; margin-top: 10px;">
      <div style="border-radius: 18px; padding: 10px 14px; background: #F5F0FD; border: 2px solid #6A31E1;"><div style="{LABEL}">From</div><div style="{FRED} font-size: 34px; line-height: 1.1;">6:00</div></div>
      <div style="border-radius: 18px; padding: 10px 14px; background: #ffffff; border: 1px solid #E7DFFB;"><div style="{LABEL}">To</div><div style="{FRED} font-size: 34px; line-height: 1.1;">6:30</div></div>
    </div>
    <div style="position: relative; display: flex; justify-content: center; gap: 4px; margin-top: 6px; height: 170px; overflow: hidden;">
      <div style="position: absolute; left: 70px; right: 70px; top: 102px; height: 34px; border-radius: 9px; background: #F2F0F7;"></div>
      <div style="position: relative; display: flex; gap: 4px; margin-top: 0;">{wheel(["03","04","05","06","07","08","09"], 3)}{wheel(["45","50","55","00","05","10","15"], 3)}</div>
    </div>
    <p style="margin: 2px 0 0; text-align: center; font-size: 14px; color: #4A4462;">30 minutes. Sam picks the minute inside it.</p>
    <div style="margin-top: 16px;"><span style="{LABEL}">Same on</span></div>
    <div style="display: flex; gap: 8px; margin-top: 8px;">{chip("Only Monday", True)}{chip("Weekdays")}{chip("Every day")}</div>
  </div>
</div>'''

# ---------------- Sam's side: range, next morning, saved alarms
SAVED = [("Thu 26 Nov", "0:07", "Good morning sunshine ☀️", [6,12,20,10,24,16,8,20,14,9]),
         ("Tue 24 Nov", "0:12", "I will not snooze 🙅", [8,16,10,22,12,18,6,14,20,10]),
         ("Sun 22 Nov", "0:05", "", [10,6,18,12,8,16,22,10,6,12]),
         ("Fri 20 Nov", "0:09", "Coffee first ☕ then I'm yours", [12,20,8,14,24,10,16,6,18,12])]
def saved_row(d, length, say, hs, i):
    sent = f'<div style="margin-top: 4px; font-size: 13px; color: #4A4462; white-space: nowrap; overflow: hidden; text-overflow: ellipsis;">“{say}”</div>' if say else '<div style="margin-top: 4px; font-size: 13px; color: #A9A2C2;">No sentence</div>'
    return f'''<div style="display: flex; align-items: center; gap: 12px; padding: 12px 14px; {"border-top: 1px solid #F0EBFA;" if i else ""}">
      <button aria-label="Listen" style="width: 40px; height: 40px; border-radius: 20px; border: 0; background: #F5F0FD; color: #5B24CF; display: flex; align-items: center; justify-content: center; flex-shrink: 0;">{ICON["play"]}</button>
      <div style="flex-grow: 1; min-width: 0;">
        <div style="display: flex; align-items: center; gap: 8px;"><span style="font-size: 15px; font-weight: 700;">{d}</span><span style="display: inline-flex; align-items: center; gap: 2px; height: 14px;">{bars([h//2 for h in hs], "#B9A6FF", 2)}</span><span style="font-size: 13px; color: #625C7A; font-variant-numeric: tabular-nums;">{length}</span></div>
        {sent}
      </div>
      <button style="height: 36px; padding: 0 14px; border-radius: 18px; border: 0; background: #6A31E1; color: #ffffff; font-size: 14px; font-weight: 700; {SANS} flex-shrink: 0;">Use</button>
    </div>'''
sam_side = f'''<div style="{SHELL} background: #ffffff; padding: 58px 20px 24px;">
  {nav("Sam's mornings")}
  <div style="{CARD} margin-top: 14px; background: #F5F0FD; border-color: #F5F0FD;">
    <div style="display: flex; align-items: center; justify-content: space-between;"><span style="{LABEL}">Next · Monday, their time</span>{tag("Not set", None, "#625C7A", "#ffffff")}</div>
    <div style="{FRED} font-size: 46px; line-height: 1; letter-spacing: -0.02em; margin-top: 10px;">6:00{TO}6:30</div>
    <div style="margin-top: 8px; font-size: 14px; color: #625C7A;">1:30 to 2:00 for you</div>
    <div style="margin-top: 12px;">{days({0,1,2,3,4,5})}</div>
  </div>
  <button style="{VPILL} width: 100%; height: 56px; border-radius: 28px; margin-top: 14px; font-size: 17px;">{ICON["mic"]}Record a new one</button>
  <div style="display: flex; align-items: baseline; justify-content: space-between; margin-top: 22px;"><span style="{LABEL}">Saved on this phone</span><span style="font-size: 12px; color: #A9A2C2;">swipe to delete</span></div>
  <div style="margin-top: 8px; border-radius: 22px; border: 1px solid #E7DFFB; overflow: hidden;">{"".join(saved_row(*r, i) for i, r in enumerate(SAVED))}</div>
</div>'''

# ---------------- The sheet, with a saved alarm and the sentence templates
TEMPLATES = ["I'm up, I promise", "Good morning sunshine ☀️", "I will not snooze 🙅", "I love you more than my pillow 🛏️",
             "Coffee first ☕ then I'm yours", "Alex is the best alarm ever ⏰"]
def use_sheet():
    ticks_fill = 77
    tpl = "".join(chip(t, t == "Good morning sunshine ☀️") for t in TEMPLATES)
    return f'''<div style="width: 390px; height: 844px; box-sizing: border-box; background: #3C3650; {SANS} color: #17132A; padding-top: 54px;">
  <div style="height: 790px; box-sizing: border-box; background: #ffffff; border-radius: 32px 32px 0 0; padding: 8px 20px 28px; display: flex; flex-direction: column;">
    <div style="width: 36px; height: 5px; border-radius: 3px; background: #D9D4E6; align-self: center;"></div>
    <div style="display: flex; align-items: center; justify-content: space-between; height: 44px; margin-top: 6px;">
      <button style="height: 44px; padding: 0; border: 0; background: transparent; color: #5B24CF; font-size: 17px; {SANS}">Cancel</button>
      <div style="font-size: 17px; font-weight: 700;">Sam's Monday</div>
      <div style="width: 52px;"></div>
    </div>
    <div style="margin-top: 12px;"><span style="{LABEL}">Your voice</span></div>
    <div style="margin-top: 8px; display: flex; align-items: center; gap: 12px; padding: 10px 6px 10px 10px; border-radius: 22px; background: #F5F0FD;">
      <button aria-label="Listen" style="width: 44px; height: 44px; border-radius: 22px; border: 0; background: #6A31E1; color: #ffffff; display: flex; align-items: center; justify-content: center; flex-shrink: 0;">{ICON["play"]}</button>
      <div style="flex-grow: 1;"><div style="font-size: 15px; font-weight: 700;">Saved · Thu 26 Nov</div><div style="font-size: 13px; color: #625C7A;">0:07</div></div>
      <button style="height: 44px; padding: 0 10px; border: 0; background: transparent; color: #5B24CF; font-size: 15px; font-weight: 700; {SANS}">Change</button>
    </div>

    <div style="margin-top: 18px; display: flex; align-items: center; justify-content: space-between;"><span style="{LABEL}">Rings at</span>
      <button style="height: 32px; padding: 0 12px; border-radius: 16px; border: 0; background: #F5F0FD; color: #5B24CF; font-size: 13px; font-weight: 700; {SANS}">Surprise me</button></div>
    <div style="display: flex; align-items: baseline; gap: 12px; margin-top: 2px;">
      <span style="{FRED} font-size: 56px; line-height: 1; letter-spacing: -0.02em; color: #5B24CF;">6:23</span>
      <span style="font-size: 14px; line-height: 1.25; color: #625C7A;">their time<br>1:53 for you</span>
    </div>
    <div style="position: relative; margin-top: 10px; height: 30px;">
      <div style="position: absolute; left: 0; right: 0; top: 13px; height: 4px; border-radius: 2px; background: #ECE8F5;"></div>
      <div style="position: absolute; left: 0; width: {ticks_fill}%; top: 13px; height: 4px; border-radius: 2px; background: #6A31E1;"></div>
      <div style="position: absolute; left: calc({ticks_fill}% - 14px); top: 1px; width: 28px; height: 28px; border-radius: 14px; background: #ffffff; box-shadow: 0 2px 8px rgba(23,19,42,0.25);"></div>
    </div>
    <div style="display: flex; justify-content: space-between; font-size: 12px; color: #625C7A; margin-top: 2px;"><span>6:00</span><span>6:30</span></div>

    <div style="margin-top: 18px;"><span style="{LABEL}">Make Sam type it</span> <span style="font-size: 12px; color: #625C7A;">· came with this alarm</span></div>
    <div style="margin-top: 8px; display: flex; align-items: center; height: 50px; padding: 0 14px; border-radius: 16px; background: #F5F0FD; border: 2px solid #6A31E1; box-sizing: border-box;">
      <span style="font-size: 16px; font-weight: 600;">Good morning sunshine ☀️</span><span aria-hidden="true" style="width: 2px; height: 20px; background: #6A31E1; margin-left: 1px;"></span>
      <span style="margin-left: auto; font-size: 12px; color: #625C7A; white-space: nowrap;">23/40 · ☀️ 1/3</span>
    </div>
    <div style="margin-top: 10px; font-size: 13px; font-weight: 600; color: #625C7A;">Ideas</div>
    <div style="margin: 6px -20px 0; padding: 0 20px; display: flex; gap: 8px; overflow: hidden;">{tpl}</div>

    <p style="margin: auto 0 10px; text-align: center; font-size: 14px; color: #625C7A;">Sam won't know until it rings.</p>
    <button style="{VPILL} width: 100%; height: 56px; border-radius: 28px; font-size: 17px;">Send to Sam</button>
  </div>
</div>'''

# ---------------- The emoji hunt
EMOJI = "😀😃😄😁😆🥹😅😂🤣🥲☺️😊😇🙂🙃😉😌😍🥰😘😗😙😚😋😛😝😜🤪🤨🧐🤓😎"
SUN = "☀️🌤️⛅🌥️☁️🌦️🌧️⛈️🌩️🌨️❄️☃️⛄🌬️💨🌪️🌫️🌈☔💧💦🌊🌞🌝🌛🌜🌚🌕🌖🌗🌘🌑"
import unicodedata
def graphemes(s):
    out, cur = [], ""
    for ch in s:
        if cur and (unicodedata.category(ch) in ("Mn", "Me") or ch in "️‍" or cur.endswith("‍")):
            cur += ch
        else:
            if cur: out.append(cur)
            cur = ch
    if cur: out.append(cur)
    return out
def emoji_grid(chars):
    cells = "".join(f'<div style="height: 40px; display: flex; align-items: center; justify-content: center; font-size: 28px;">{c}</div>' for c in graphemes(chars)[:32])
    return f'<div style="display: grid; grid-template-columns: repeat(8, 1fr); gap: 2px 0; padding: 0 6px;">{cells}</div>'
emoji_hunt = f'''<div style="{SHELL} background: #FFF6EC; padding: 58px 20px 0;">
  <div style="display: flex; align-items: center; justify-content: space-between; height: 44px;">
    {round_btn("x", "Close", "#ffffff")}
    <div style="display: flex; align-items: center; gap: 8px; height: 36px; padding: 0 14px; border-radius: 18px; background: #ffffff; font-size: 14px; font-weight: 700;"><span style="width: 9px; height: 9px; border-radius: 50%; background: #FF3B30;"></span>Filming <span style="color: #625C7A; font-weight: 600;">· only Sam sees it</span></div>
    <div style="width: 44px;"></div>
  </div>
  <div style="margin-top: 10px; font-size: 14px; font-weight: 600; color: #625C7A;">Type what Sam wrote to end the alarm</div>
  <h1 style="margin: 2px 0 0; {FRED} font-size: 28px; line-height: 1.1;">Good morning sunshine ☀️</h1>
  <div style="position: relative; margin-top: 10px; flex-grow: 1; min-height: 0; border-radius: 28px; overflow: hidden; background: linear-gradient(170deg, #A39486 0%, #6E6158 45%, #2E2824 100%);">
    <svg viewBox="0 0 200 260" width="200" height="260" fill="none" stroke="#ffffff" stroke-opacity="0.85" stroke-width="3.6" stroke-linecap="round" aria-hidden="true" style="position: absolute; left: 75px; top: -20px;"><path d="M40 112 C46 52 154 48 162 108"></path><ellipse cx="101" cy="140" rx="62" ry="74"></ellipse><path d="M68 142 q13 -9 26 0 M108 142 q13 -9 26 0"></path><path d="M90 184 q11 -8 22 0"></path></svg>
    <div style="position: absolute; left: 14px; right: 14px; bottom: 44px; {FRED} color: #ffffff; font-size: 30px; line-height: 1.1; text-shadow: 0 2px 10px rgba(0,0,0,0.75);">Good morning sunshine 🌞</div>
    <div style="position: absolute; left: 14px; bottom: 12px; display: inline-flex; align-items: center; gap: 6px; height: 26px; padding: 0 10px; border-radius: 13px; background: rgba(255,255,255,0.92); font-size: 12px; font-weight: 700; color: #17132A;">Close. Not that sun.</div>
  </div>
  <div aria-hidden="true" style="margin: 10px -20px 0; background: #D3D5DB; padding: 8px 0 0; height: 300px; box-sizing: border-box; display: flex; flex-direction: column;">
    <div style="margin: 0 8px 6px; height: 34px; border-radius: 10px; background: #ffffff; display: flex; align-items: center; padding: 0 10px; font-size: 15px; color: #17132A;">sun<span style="width: 2px; height: 18px; background: #0A84FF; margin-left: 1px;"></span></div>
    {emoji_grid(SUN)}
    <div style="margin-top: auto; display: flex; justify-content: space-around; padding: 6px 0 10px; font-size: 18px; color: #625C7A;"><span>ABC</span><span>🕘</span><span>😀</span><span>🐻</span><span>🍔</span><span>⚽️</span><span>⌫</span></div>
  </div>
</div>'''

boards = {
  "TSHome.dc.html": ("Home · two sides", home("Your alarm rings in about 7 hours.", "tonight", "notset", False), "1 · Home: you, and Sam"),
  "TSHomeMorning.dc.html": ("Home · morning", home("Good morning.", "morning", "set", True), "2 · Home, the morning after"),
  "TSYou.dc.html": ("Your mornings", you_side, "3 · Your side: a range per day"),
  "TSDay.dc.html": ("Edit a day", day_sheet, "4 · Editing one day"),
  "TSSam.dc.html": ("Sam's mornings", sam_side, "5 · Sam's side: next morning, saved alarms"),
  "TSUse.dc.html": ("Use a saved alarm", use_sheet(), "6 · A saved alarm, its sentence, ideas"),
  "TSEmoji.dc.html": ("The emoji hunt", emoji_hunt, "7 · Waking up: the emoji hunt"),
}
pos = {"TSHome": (0, 0), "TSHomeMorning": (470, 0), "TSYou": (0, 1200), "TSDay": (470, 1200), "TSSam": (0, 2400), "TSUse": (470, 2400), "TSEmoji": (940, 2400)}
d = json.load(open("canvas.json"))
if not any(p["id"] == "twosides" for p in d["pages"]):
    d["pages"].append({"id": "twosides", "name": "Two sides: you and Sam"})
d["launch"] = {"view": "canvas", "page": "twosides"}
for name, (title, body, label) in boards.items():
    open(name, "w").write(board(title, "#ffffff", body))
    x, y = pos[name.replace(".dc.html", "")]
    d["boards"][name] = {"x": x, "y": y, "w": 390, "h": 844, "title": label, "page": "twosides"}
    if name not in d["order"]: d["order"].append(name)
d["notes"].update({
  "ttitle1": {"x": 0, "y": -300, "text": "Home: your side and Sam's side", "kind": "title1", "maxW": 1800, "page": "twosides"},
  "ttitle2": {"x": 0, "y": 960, "text": "Your side: when you wake up", "kind": "title1", "maxW": 1800, "page": "twosides"},
  "ttitle3": {"x": 0, "y": 2160, "text": "Sam's side: what wakes Sam up", "kind": "title1", "maxW": 1800, "page": "twosides"},
  "thome": {"x": 940, "y": 0, "w": 390, "page": "twosides", "fill": "purple",
    "text": "Two doors, the same two every time. Yours: the range you set and what tomorrow holds (Sam set it, backup only, off). Sam's: Sam's range in Sam's time, then Record or Saved. Tapping a card opens its side. The states drawn on the page before (rang, coming back, alarms off) live inside your card."},
  "tyou": {"x": 940, "y": 1200, "w": 390, "page": "twosides", "fill": "purple",
    "text": "You set a range per day: from, to, and on or off. Sam picks the exact minute inside it. \"Same on: weekdays / every day\" saves setting Monday to Friday five times. A range lasts 15 minutes to 3 hours. On a day that's off nothing rings, and Sam sees \"Off on Sunday, next one Monday\"."},
  "tsam": {"x": 1410, "y": 2400, "w": 390, "page": "twosides", "fill": "purple",
    "text": "Saved alarms live on this phone: every recording is kept by itself, newest first, swipe to delete. Use brings its sentence, which you can edit. Ideas are ready-made sentences; Alex is your name, filled in."},
  "temoji": {"x": 1410, "y": 2720, "w": 390, "page": "twosides", "fill": "orange",
    "text": "Sentence rules: 40 characters and 3 emojis at most. Letters forgive (capitals, accents, punctuation, spaces). Emojis must be the exact ones, in order: 🌞 is not ☀️. The emoji keyboard's search is the hunt, and it's on camera."},
  "tlater": {"x": 1410, "y": 3040, "w": 390, "page": "twosides", "fill": "gray",
    "text": "Later: background music under the voice, and customizing the alarm."},
  "tsuper": {"x": 0, "y": 3400, "w": 860, "page": "alarmlist", "fill": "gray",
    "text": "Replaced by the page \"Two sides: you and Sam\" (29 Nov)."},
})
json.dump(d, open("canvas.json", "w"), indent=1)
print("boards:", ", ".join(boards))
