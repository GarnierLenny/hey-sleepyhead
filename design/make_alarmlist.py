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
SHELL = "width: 390px; height: 844px; box-sizing: border-box; color: #17132A; font-family: -apple-system, 'SF Pro Text', system-ui, sans-serif; display: flex; flex-direction: column;"
LABEL = "font-size: 12px; font-weight: 700; letter-spacing: 0.06em; text-transform: uppercase; color: #625C7A;"
ROW = "border-radius: 26px; border: 1px solid #E7DFFB; background: #ffffff; padding: 16px 18px 18px;"
TIME = FRED + " font-size: 56px; line-height: 1; letter-spacing: -0.02em; font-variant-numeric: tabular-nums;"
PILL = "height: 48px; border-radius: 24px; border: 0; font-size: 16px; font-weight: 700; font-family: inherit; display: flex; align-items: center; justify-content: center; gap: 8px; width: 100%;"
VIOLET_PILL = PILL + " background: #6A31E1; color: #ffffff; box-shadow: 0 6px 14px rgba(106,49,225,0.22);"
SOFT_PILL = PILL + " background: #F5F0FD; color: #5B24CF;"

GEAR = '''<button aria-label="Settings" style="width: 44px; height: 44px; border-radius: 22px; border: 0; background: #F5F0FD; display: flex; align-items: center; justify-content: center; padding: 0;">
      <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="#17132A" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="12" cy="12" r="3"></circle><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 1 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 1 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 1 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 1 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"></path></svg>
    </button>'''
ICON = {
  "mic": '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="9" y="3" width="6" height="11" rx="3"></rect><path d="M5 11a7 7 0 0 0 14 0"></path><path d="M12 18v3"></path></svg>',
  "video": '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="2" y="6" width="14" height="12" rx="3"></rect><path d="M16 10l6-3v10l-6-3z"></path></svg>',
  "keys": '<svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="2" y="6" width="20" height="12" rx="3"></rect><path d="M6 10h.01M10 10h.01M14 10h.01M18 10h.01M8 14h8"></path></svg>',
  "play": '<svg width="14" height="14" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M7 4.5v15a1 1 0 0 0 1.5.9l12-7.5a1 1 0 0 0 0-1.8l-12-7.5A1 1 0 0 0 7 4.5z"></path></svg>',
  "lock": '<svg width="12" height="12" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true"><path d="M7 10V7a5 5 0 0 1 10 0v3h1a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2v-8a2 2 0 0 1 2-2h1zm2 0h6V7a3 3 0 0 0-6 0v3z"></path></svg>',
  "check": '<svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="3.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"></path></svg>',
  "chev": '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="#625C7A" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M9 5l7 7-7 7"></path></svg>',
  "bellslash": '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M8.7 3.7A6 6 0 0 1 18 8c0 3 .7 5 1.5 6.5M6.3 6.4A6 6 0 0 0 6 8c0 7-3 9-3 9h13"></path><path d="M10.3 21a1.9 1.9 0 0 0 3.4 0"></path><path d="M2 2l20 20"></path></svg>',
}
def tag(text, icon, fg="#5B24CF", bg="#F5F0FD"):
    return f'<span style="display: inline-flex; align-items: center; gap: 5px; height: 26px; padding: 0 10px; border-radius: 13px; background: {bg}; color: {fg}; font-size: 12px; font-weight: 700;">{ICON[icon]}{text}</span>'
def bars(hs, color="#6A31E1", w=3):
    return "".join(f'<div style="width: {w}px; border-radius: 2px; background: {color}; height: {h}px; flex-shrink: 0;"></div>' for h in hs)
DASH = '<span style="font-family: -apple-system, system-ui, sans-serif; font-weight: 300; font-size: 0.55em; color: #B5ADCB; margin: 0 6px; vertical-align: 0.22em;">to</span>'
DASH_DARK = DASH.replace("#B5ADCB", "rgba(255,255,255,0.35)")
VOICE = [6, 12, 18, 9, 22, 14, 8, 18, 24, 12, 7, 16]

def header(line, line_color="#625C7A"):
    return f'''<div style="display: flex; align-items: center; justify-content: space-between; height: 44px;">
    <div style="{FRED} font-size: 23px; letter-spacing: -0.01em; color: #6A31E1;">hey sleepyhead</div>
    {GEAR}
  </div>
  <div style="margin-top: 18px; font-size: 17px; font-weight: 600; color: {line_color};">{line}</div>'''

def your_row(kind):
    if kind == "sealed":
        return f'''<div style="{ROW} margin-top: 12px;">
    <div style="display: flex; align-items: center; justify-content: space-between;"><span style="{LABEL}">Your alarm · from Sam</span>{tag("Sealed", "lock")}</div>
    <div style="display: flex; align-items: center; justify-content: space-between; margin-top: 10px;">
      <span style="{TIME}">6:00{DASH}6:30</span>{ICON["chev"]}
    </div>
    <div style="margin-top: 8px; font-size: 14px; line-height: 1.35; color: #4A4462;">Sam's voice, at a minute Sam picked.</div>
  </div>'''
    if kind == "backup":
        return f'''<div style="{ROW} margin-top: 12px;">
    <div style="display: flex; align-items: center; justify-content: space-between;"><span style="{LABEL}">Your alarm · backup</span></div>
    <div style="display: flex; align-items: center; justify-content: space-between; margin-top: 10px;">
      <span style="{TIME}">6:30</span>{ICON["chev"]}
    </div>
    <div style="margin-top: 8px; font-size: 14px; line-height: 1.35; color: #4A4462;">A normal tone until Sam records one.</div>
  </div>'''
    if kind == "morning":
        return f'''<div style="{ROW} margin-top: 12px; background: #F5F0FD; border-color: #F5F0FD;">
    <div style="display: flex; align-items: center; justify-content: space-between;"><span style="{LABEL}">Your alarm · from Sam</span>{tag("Rang", "check", "#5B24CF", "#ffffff")}</div>
    <div style="display: flex; align-items: center; gap: 14px; margin-top: 10px;">
      <span style="{TIME}">6:12</span>
      <button aria-label="Hear Sam's message again" style="margin-left: auto; height: 40px; padding: 0 14px 0 12px; border-radius: 20px; border: 0; background: #ffffff; color: #5B24CF; font-size: 14px; font-weight: 700; font-family: inherit; display: flex; align-items: center; gap: 8px;">{ICON["play"]}<span style="display: flex; align-items: center; gap: 2px; height: 18px;">{bars([5,10,15,8,14,9,5], "#6A31E1", 2)}</span>0:12</button>
    </div>
    <button style="{VIOLET_PILL} margin-top: 14px;">{ICON["video"]}Reply to Sam</button>
  </div>'''
    if kind == "back":
        return f'''<div style="{ROW} margin-top: 12px; border: 2px solid #6A31E1;">
    <div style="display: flex; align-items: center; justify-content: space-between;"><span style="{LABEL}">Your alarm · from Sam</span>{tag("Rings again", "check", "#ffffff", "#6A31E1").replace(ICON["check"], "")}</div>
    <div style="display: flex; align-items: baseline; gap: 10px; margin-top: 10px;">
      <span style="{TIME} color: #5B24CF;">11:52</span><span style="font-size: 14px; color: #625C7A;">4 rings left</span>
    </div>
    <div style="margin-top: 8px; font-size: 14px; line-height: 1.35; color: #4A4462;">Until you type <b style="color: #17132A;">“I'm up, I promise”</b>.</div>
    <button style="{VIOLET_PILL} margin-top: 14px;">{ICON["keys"]}Type it and end it</button>
  </div>'''
    if kind == "off":
        return f'''<div style="border-radius: 26px; background: #17132A; color: #ffffff; padding: 16px 18px 18px; margin-top: 12px;">
    <div style="display: flex; align-items: center; justify-content: space-between;"><span style="{LABEL} color: rgba(255,255,255,0.7);">Your alarm · from Sam</span>{tag("Off", "bellslash", "#ffffff", "rgba(255,255,255,0.14)")}</div>
    <div style="margin-top: 10px; {TIME} color: rgba(255,255,255,0.35);">6:00{DASH_DARK}6:30</div>
    <div style="margin-top: 8px; font-size: 14px; line-height: 1.35; color: rgba(255,255,255,0.85);">Alarms are off for Hey Sleepyhead. Nothing rings, not even your backup.</div>
    <button style="{PILL} margin-top: 14px; background: #ffffff; color: #17132A;">Allow alarms</button>
  </div>'''

def sam_row(kind):
    if kind == "empty":
        return f'''<div style="{ROW} margin-top: 12px;">
    <div style="display: flex; align-items: center; justify-content: space-between;"><span style="{LABEL}">Sam's alarm · from you</span></div>
    <div style="display: flex; align-items: baseline; gap: 10px; margin-top: 10px;">
      <span style="{TIME} color: #C9C2DB;">Not set</span>
    </div>
    <div style="margin-top: 8px; font-size: 14px; line-height: 1.35; color: #4A4462;">Sam wakes between 6:00 and 6:30, their time.</div>
    <button style="{VIOLET_PILL} margin-top: 14px;">{ICON["mic"]}Record Sam's alarm</button>
  </div>'''
    if kind == "set":
        return f'''<div style="{ROW} margin-top: 12px;">
    <div style="display: flex; align-items: center; justify-content: space-between;"><span style="{LABEL}">Sam's alarm · from you</span>{tag("Set", "check")}</div>
    <div style="display: flex; align-items: center; justify-content: space-between; margin-top: 10px;">
      <span style="display: flex; align-items: baseline; gap: 10px;"><span style="{TIME}">6:23</span><span style="font-size: 14px; line-height: 1.25; color: #625C7A;">their time<br>1:53 for you</span></span>{ICON["chev"]}
    </div>
    <div style="margin-top: 12px; display: flex; flex-wrap: wrap; gap: 8px;">
      <span style="display: inline-flex; align-items: center; gap: 6px; height: 30px; padding: 0 12px; border-radius: 15px; background: #F5F0FD; color: #5B24CF; font-size: 13px; font-weight: 700;">{ICON["play"]}Your voice · 0:07</span>
      <span style="display: inline-flex; align-items: center; gap: 6px; height: 30px; padding: 0 12px; border-radius: 15px; background: #F5F0FD; color: #5B24CF; font-size: 13px; font-weight: 700;">{ICON["keys"].replace('width="20" height="20"', 'width="15" height="15"')}“Good morning sunshine”</span>
    </div>
  </div>'''

def reply_strip(kind):
    if kind == "none":
        return '<p style="margin: auto 0 0; text-align: center; font-size: 14px; color: #625C7A;">Sam\'s replies show up here.</p>'
    return f'''<button style="margin-top: auto; display: flex; align-items: center; gap: 14px; padding: 10px; border-radius: 22px; border: 1px solid #E7DFFB; background: #ffffff; font-family: inherit; text-align: left;">
    <div style="width: 52px; height: 68px; border-radius: 12px; background: linear-gradient(170deg, #A39486 0%, #6E6158 45%, #2E2824 100%); flex-shrink: 0;"></div>
    <div style="flex-grow: 1;"><div style="font-size: 15px; font-weight: 700; color: #17132A;">Sam woke up to you</div><div style="font-size: 13px; color: #625C7A; margin-top: 2px;">This morning, 6:24 their time</div></div>
    <span style="width: 40px; height: 40px; border-radius: 20px; background: #F5F0FD; color: #5B24CF; display: flex; align-items: center; justify-content: center;">{ICON["play"]}</span>
  </button>'''

def home(line, your, sam, reply, line_color="#625C7A"):
    return f'''<div style="{SHELL} background: #ffffff; padding: 58px 20px 28px;">
  {header(line, line_color)}
  {your_row(your)}
  {sam_row(sam)}
  {reply_strip(reply)}
</div>'''

boards = {
  "ALTonight.dc.html": ("Home · tonight", home("Your alarm rings in about 7 hours.", "sealed", "empty", "none"), "1 · Tonight: Sam set yours, yours isn't sent"),
  "ALSet.dc.html": ("Home · both set", home("Done for tonight. Go to sleep.", "sealed", "set", "reply"), "2 · Both alarms set"),
  "ALEmpty.dc.html": ("Home · nothing from Sam", home("Your backup rings in about 7 hours.", "backup", "empty", "none"), "3 · Nothing from Sam yet"),
  "ALMorning.dc.html": ("Home · the morning", home("Good morning.", "morning", "empty", "reply"), "4 · The morning after"),
  "ALBack.dc.html": ("Home · it comes back", home("Sam isn't done with you.", "back", "set", "none", "#5B24CF"), "5 · You pressed Stop: it comes back"),
  "ALOff.dc.html": ("Home · alarms off", home("Nothing will ring tomorrow.", "off", "set", "none", "#17132A"), "6 · Alarms are off"),
}

# ---------- the one-sheet recording
def sheet(voice_state):
    dim = 'opacity: 0.35;' if voice_state == "recording" else ''
    ticks = "".join(f'<div style="width: 2px; height: {14 if i % 5 else 22}px; border-radius: 1px; background: {"#7E7799" if i % 5 == 0 else "#C9C2DB"};"></div>' for i in range(31))
    if voice_state == "empty":
        voice = f'''<button style="width: 100%; display: flex; align-items: center; gap: 14px; padding: 14px; border-radius: 22px; background: #F5F0FD; border: 0; font-family: inherit; text-align: left;">
        <span style="width: 56px; height: 56px; border-radius: 28px; background: radial-gradient(circle at 34% 26%, rgba(255,255,255,0.95) 0 5%, rgba(255,255,255,0) 17%), radial-gradient(circle at 50% 62%, #8A6CFC 0%, #6A31E1 58%, #4E1DB8 100%); box-shadow: 0 8px 16px rgba(106,49,225,0.3); color: #ffffff; display: flex; align-items: center; justify-content: center; flex-shrink: 0;">{ICON["mic"].replace('width="18" height="18"', 'width="22" height="22"')}</span>
        <span><span style="display: block; font-size: 16px; font-weight: 700; color: #17132A;">Tap to record</span><span style="display: block; font-size: 13px; color: #625C7A; margin-top: 2px;">Up to 30 seconds. It plays loud.</span></span>
      </button>'''
        send = f'<button disabled style="{VIOLET_PILL} height: 56px; border-radius: 28px; font-size: 17px; opacity: 0.4; box-shadow: none;">Send to Sam</button>'
    elif voice_state == "done":
        voice = f'''<div style="display: flex; align-items: center; gap: 12px; padding: 10px 6px 10px 10px; border-radius: 22px; background: #F5F0FD;">
        <button aria-label="Listen" style="width: 44px; height: 44px; border-radius: 22px; border: 0; background: #6A31E1; color: #ffffff; display: flex; align-items: center; justify-content: center; flex-shrink: 0;">{ICON["play"]}</button>
        <div aria-hidden="true" style="flex-grow: 1; display: flex; align-items: center; gap: 3px; height: 30px; overflow: hidden;">{bars([6,12,20,10,24,16,8,20,28,14,9,22,16,6,12,24,18,9])}</div>
        <span style="font-size: 14px; font-weight: 600; color: #4A4462; font-variant-numeric: tabular-nums;">0:07</span>
        <button style="height: 44px; padding: 0 10px; border: 0; background: transparent; color: #5B24CF; font-size: 15px; font-weight: 700; font-family: inherit;">Redo</button>
      </div>'''
        send = f'<button style="{VIOLET_PILL} height: 56px; border-radius: 28px; font-size: 17px;">Send to Sam</button>'
    else:
        voice = f'''<div style="display: flex; align-items: center; gap: 14px; padding: 14px; border-radius: 22px; background: #FFF1F0; border: 2px solid #FF3B30;">
        <button aria-label="Stop recording" style="width: 56px; height: 56px; border-radius: 28px; border: 0; padding: 0; background: radial-gradient(circle at 34% 26%, rgba(255,255,255,0.95) 0 5%, rgba(255,255,255,0) 17%), radial-gradient(circle at 50% 62%, #8A6CFC 0%, #6A31E1 58%, #4E1DB8 100%); box-shadow: 0 8px 16px rgba(106,49,225,0.3); display: flex; align-items: center; justify-content: center; flex-shrink: 0;"><span style="width: 18px; height: 18px; border-radius: 5px; background: #FF3B30; box-shadow: 0 0 0 3px rgba(255,255,255,0.92);"></span></button>
        <div style="flex-grow: 1;">
          <div style="display: flex; align-items: center; gap: 8px; font-size: 14px; font-weight: 700; color: #C4271D;"><span style="width: 9px; height: 9px; border-radius: 50%; background: #FF3B30;"></span>Recording <span style="color: #17132A; font-variant-numeric: tabular-nums;">0:04</span><span style="color: #625C7A; font-weight: 600;">of 0:30</span></div>
          <div aria-hidden="true" style="margin-top: 8px; display: flex; align-items: center; gap: 3px; height: 26px;">{bars([4,8,14,22,12,18,6,4,4,4,4,4,4,4,4,4], "#6A31E1")}</div>
        </div>
      </div>'''
        send = f'<button disabled style="{VIOLET_PILL} height: 56px; border-radius: 28px; font-size: 17px; opacity: 0.4; box-shadow: none;">Send to Sam</button>'
    return f'''<div style="width: 390px; height: 844px; box-sizing: border-box; background: #3C3650; font-family: -apple-system, 'SF Pro Text', system-ui, sans-serif; color: #17132A; padding-top: 54px;">
  <div style="height: 790px; box-sizing: border-box; background: #ffffff; border-radius: 32px 32px 0 0; padding: 8px 20px 28px; display: flex; flex-direction: column;">
    <div style="width: 36px; height: 5px; border-radius: 3px; background: #D9D4E6; align-self: center;"></div>
    <div style="display: flex; align-items: center; justify-content: space-between; height: 44px; margin-top: 6px;">
      <button style="height: 44px; padding: 0; border: 0; background: transparent; color: #5B24CF; font-size: 17px; font-family: inherit;">Cancel</button>
      <div style="font-size: 17px; font-weight: 700;">Sam's alarm</div>
      <div style="width: 52px;"></div>
    </div>

    <div style="{dim}">
      <div style="margin-top: 14px; display: flex; align-items: center; justify-content: space-between;"><span style="{LABEL}">Rings at</span>
        <button style="height: 32px; padding: 0 12px; border-radius: 16px; border: 0; background: #F5F0FD; color: #5B24CF; font-size: 13px; font-weight: 700; font-family: inherit;">Surprise me</button></div>
      <div style="display: flex; align-items: baseline; gap: 12px; margin-top: 4px;">
        <span style="{FRED} font-size: 64px; line-height: 1; letter-spacing: -0.02em; color: #5B24CF; font-variant-numeric: tabular-nums;">6:23</span>
        <span style="font-size: 14px; line-height: 1.25; color: #625C7A;">their time<br>1:53 for you</span>
      </div>
      <div style="position: relative; margin-top: 14px; height: 30px;">
        <div style="position: absolute; left: 0; right: 0; top: 13px; height: 4px; border-radius: 2px; background: #ECE8F5;"></div>
        <div style="position: absolute; left: 0; width: 77%; top: 13px; height: 4px; border-radius: 2px; background: #6A31E1;"></div>
        <div style="position: absolute; left: calc(77% - 14px); top: 1px; width: 28px; height: 28px; border-radius: 14px; background: #ffffff; box-shadow: 0 2px 8px rgba(23,19,42,0.25);"></div>
      </div>
      <div style="display: flex; justify-content: space-between; font-size: 12px; color: #625C7A; margin-top: 2px;"><span>6:00</span><span>6:30</span></div>
    </div>

    <div style="margin-top: 22px;"><span style="{LABEL}">Your voice</span></div>
    <div style="margin-top: 8px;">{voice}</div>

    <div style="{dim}">
      <div style="margin-top: 22px;"><span style="{LABEL}">Make Sam type it</span> <span style="font-size: 12px; color: #625C7A;">· optional</span></div>
      <div style="margin-top: 8px; display: flex; align-items: center; height: 50px; padding: 0 14px; border-radius: 16px; background: #F5F0FD; border: 1px solid #E7DFFB; box-sizing: border-box;">
        <span style="font-size: 16px; font-weight: 600; color: {"#17132A" if voice_state == "done" else "#A9A2C2"};">{"Good morning sunshine" if voice_state == "done" else "I'm up, I promise"}</span>
        <span style="margin-left: auto; font-size: 12px; color: #625C7A;">{"21" if voice_state == "done" else "0"} of 60</span>
      </div>
      <div style="margin-top: 6px; font-size: 13px; line-height: 1.35; color: #625C7A;">Until Sam types it, the alarm comes back every 3 minutes.</div>
    </div>

    <p style="margin: auto 0 10px; text-align: center; font-size: 14px; color: #625C7A;">Sam won't know until it rings.</p>
    {send}
  </div>
</div>'''

boards["ALSheetNew.dc.html"] = ("Record · start", sheet("empty"), "7 · Sam's alarm: one sheet, opened")
boards["ALSheetRec.dc.html"] = ("Record · recording", sheet("recording"), "8 · Recording, inside the sheet")
boards["ALSheet.dc.html"] = ("Record · ready to send", sheet("done"), "9 · Ready to send")

d = json.load(open("canvas.json"))
if not any(p["id"] == "alarmlist" for p in d["pages"]):
    d["pages"].append({"id": "alarmlist", "name": "Home like an alarm app"})
d["launch"] = {"view": "canvas", "page": "alarmlist"}
xs = {"ALTonight": (0, 0), "ALSet": (470, 0), "ALEmpty": (940, 0), "ALMorning": (1410, 0), "ALBack": (1880, 0), "ALOff": (2350, 0),
      "ALSheetNew": (0, 1200), "ALSheetRec": (470, 1200), "ALSheet": (940, 1200)}
for name, (title, body, label) in boards.items():
    open(name, "w").write(board(title, "#ffffff", body))
    x, y = xs[name.replace(".dc.html", "")]
    d["boards"][name] = {"x": x, "y": y, "w": 390, "h": 844, "title": label, "page": "alarmlist"}
    if name not in d["order"]:
        d["order"].append(name)
d["notes"].update({
  "atitle": {"x": 0, "y": -300, "text": "Home, like an alarm app", "kind": "title1", "maxW": 2740, "page": "alarmlist"},
  "atitle2": {"x": 0, "y": 960, "text": "Setting Sam's alarm, in one sheet", "kind": "title1", "maxW": 2740, "page": "alarmlist"},
  "awhy": {"x": 2820, "y": 0, "w": 390, "page": "alarmlist", "fill": "purple",
    "text": "Why: every alarm app opens on the time, big, in a list that never changes shape. Ours opened on a sentence and rearranged itself five ways. Now Home is always the same two rows, yours and theirs. Only what's inside a row changes: sealed, rang, coming back, off."},
  "asecret": {"x": 2820, "y": 300, "w": 390, "page": "alarmlist", "fill": "orange",
    "text": "The line on top says \"in about 7 hours\", never a minute: the minute is Sam's secret. Your row shows the window (6:00–6:30), and tapping it changes your wake time, which leaves Settings."},
  "atoggle": {"x": 2820, "y": 560, "w": 390, "page": "alarmlist", "fill": "gray",
    "text": "No on/off toggle on the rows: skipping a morning isn't a feature yet. If people ask for it, the toggle goes on your row."},
  "akept": {"x": 1410, "y": 1200, "w": 390, "page": "alarmlist", "fill": "gray",
    "text": "One sheet like Clock's Add Alarm: the minute, your voice, the sentence, Send. Recording happens inside the sheet (the rest dims). Unchanged: the ringing, the typing screen, the reply camera and both endings."},
})
json.dump(d, open("canvas.json", "w"), indent=1)
print("boards:", ", ".join(boards))
