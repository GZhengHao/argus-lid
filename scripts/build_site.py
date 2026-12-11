#!/usr/bin/env python3
"""从 scripts/site.html（中英双语模板）生成两个独立页面，方便搜索引擎分别收录：
   docs/index.html     英文  https://gzhenghao.github.io/argus-lid/
   docs/zh/index.html  中文  https://gzhenghao.github.io/argus-lid/zh/
用法：python3 scripts/build_site.py"""
import json, os, re, datetime

BASE = "https://gzhenghao.github.io/argus-lid/"
URL = {"en": BASE, "zh": BASE + "zh/"}
REPO = "https://github.com/GZhengHao/argus-lid"
here = os.path.dirname(os.path.abspath(__file__))
docs = os.path.join(here, "..", "docs")
tpl = open(os.path.join(here, "site.html"), encoding="utf-8").read()
VERSION = re.search(r'^VERSION=(\S+)', open(os.path.join(here, "..", "build.sh")).read(), re.M).group(1)

META = {
    "en": dict(
        html_lang="en",
        title="ArgusLid: Keep your MacBook awake with the lid closed, screen off",
        desc="Free, open-source macOS menu bar app. Keep your MacBook running with the lid closed, on battery and without an external display, while every screen actually turns off. Timers, battery guard, one-tap resolution and display arrangement. macOS 14+.",
        og_title="ArgusLid: close the lid, your Mac keeps working",
        og_locale="en_US",
        lang_link='<a class="lang" href="zh/" hreflang="zh-CN" lang="zh-CN">中文</a>',
        root="",
    ),
    "zh": dict(
        html_lang="zh-CN",
        title="ArgusLid：MacBook 合盖不休眠，屏幕真熄灭 | 免费开源",
        desc="免费开源的 macOS 菜单栏工具：合上 MacBook 盖子后系统继续运行，用电池、不接显示器也行，并且熄灭所有屏幕。定时自动睡眠、电量保护、一键切换分辨率、外接屏排列。支持 macOS 14 及以上。",
        og_title="ArgusLid：合上盖子，Mac 继续干活",
        og_locale="zh_CN",
        lang_link='<a class="lang" href="../" hreflang="en" lang="en">EN</a>',
        root="../",
    ),
}

def esc(s): return s.replace("&", "&amp;").replace('"', "&quot;").replace("<", "&lt;")

def head(lang):
    m = META[lang]
    ld = {
        "@context": "https://schema.org",
        "@type": "SoftwareApplication",
        "name": "ArgusLid",
        "description": m["desc"],
        "url": URL[lang],
        "operatingSystem": "macOS 14 or later",
        "applicationCategory": "UtilitiesApplication",
        "offers": {"@type": "Offer", "price": "0", "priceCurrency": "USD"},
        "downloadUrl": REPO + "/releases/latest",
        "codeRepository": REPO,
        "license": "https://opensource.org/licenses/MIT",
        "softwareVersion": VERSION,
        "image": BASE + "og.png",
        "inLanguage": m["html_lang"],
    }
    return "\n".join([
        '<meta charset="utf-8">',
        '<meta name="viewport" content="width=device-width, initial-scale=1">',
        f'<title>{esc(m["title"])}</title>',
        f'<meta name="description" content="{esc(m["desc"])}">',
        f'<link rel="canonical" href="{URL[lang]}">',
        f'<link rel="alternate" hreflang="en" href="{URL["en"]}">',
        f'<link rel="alternate" hreflang="zh-CN" href="{URL["zh"]}">',
        f'<link rel="alternate" hreflang="x-default" href="{URL["en"]}">',
        f'<meta property="og:type" content="website">',
        f'<meta property="og:site_name" content="ArgusLid">',
        f'<meta property="og:locale" content="{m["og_locale"]}">',
        f'<meta property="og:title" content="{esc(m["og_title"])}">',
        f'<meta property="og:description" content="{esc(m["desc"])}">',
        f'<meta property="og:url" content="{URL[lang]}">',
        f'<meta property="og:image" content="{BASE}og.png">',
        '<meta property="og:image:width" content="1280">',
        '<meta property="og:image:height" content="640">',
        '<meta name="twitter:card" content="summary_large_image">',
        f'<link rel="icon" href="{m["root"]}icon.png">',
        f'<link rel="apple-touch-icon" href="{m["root"]}icon.png">',
        '<script type="application/ld+json">' + json.dumps(ld, ensure_ascii=False) + "</script>",
    ])

# 去掉另一种语言的元素：<tag class="en|zh" ...>…</tag>（模板里同名标签不嵌套）
def strip(html, drop):
    pat = re.compile(r'<(\w+)[^>]*? class="(?:[\w-]+ )*%s"[^>]*>.*?</\1>' % drop, re.S)
    return pat.sub("", html)

def unwrap(html, keep):
    # 保留的语言：只去掉语言 class，标签本身保留（有的 span 承担布局）
    html = re.sub(r' class="([\w -]+?) %s"' % keep, r' class="\1"', html)   # class="lead en" → class="lead"
    return re.sub(r' class="%s"' % keep, "", html)

for lang, other in (("en", "zh"), ("zh", "en")):
    m = META[lang]
    out = strip(tpl, other)
    out = unwrap(out, lang)
    out = (out.replace("{{HTML_LANG}}", m["html_lang"]).replace("{{HEAD}}", head(lang))
              .replace("{{LANG_LINK}}", m["lang_link"]).replace("{{VERSION}}", VERSION).replace("{{ROOT}}{{SELF}}", "./")
              .replace("{{ROOT}}", m["root"]))
    bad = [x for x in ("{{",) if x in out] + re.findall(r'class="(?:[\w-]+ )*%s"' % other, out)
    assert not bad, (lang, bad, out[max(0, out.find(bad[0])-120):out.find(bad[0])+80] if bad else "")
    path = os.path.join(docs, "index.html" if lang == "en" else "zh/index.html")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    open(path, "w", encoding="utf-8").write(out)
    print("wrote", os.path.relpath(path, os.path.join(here, "..")))

today = datetime.date.today().isoformat()
urls = "".join(f"""  <url>
    <loc>{URL[l]}</loc>
    <lastmod>{today}</lastmod>
    <xhtml:link rel="alternate" hreflang="en" href="{URL['en']}"/>
    <xhtml:link rel="alternate" hreflang="zh-CN" href="{URL['zh']}"/>
  </url>
""" for l in ("en", "zh"))
open(os.path.join(docs, "sitemap.xml"), "w").write(
    '<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" '
    'xmlns:xhtml="http://www.w3.org/1999/xhtml">\n' + urls + "</urlset>\n")
print("wrote docs/sitemap.xml")
