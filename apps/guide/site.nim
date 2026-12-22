## Writes the guide page and everything it loads, but its script, to
## `bin/guide`.

import std/[os, strutils]
import html

const
  Out = "bin/guide"
  Url = "https://allsv.github.io/nimbot/"
  Assets = [
    "assets/brand/nimbot-lockup-cream.svg",
    "assets/brand/nimbot-lockup-dark.svg",
    "assets/brand/nimbot-icon-cream.svg",
    "assets/brand/nimbot-icon-dark.svg",
    "assets/brand/nimbot-banner.png",
    "assets/fonts/NotoSans-Regular-latin.woff",
    "assets/fonts/NotoSans-Bold-latin.woff"]
  Shell = """<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>$title</title>
<meta name="description" content="$about">
<meta property="og:title" content="$title">
<meta property="og:description" content="$about">
<meta property="og:type" content="website">
<meta property="og:url" content="$url">
<meta property="og:image" content="${url}nimbot-banner.png">
<link rel="canonical" href="$url">
<meta name="color-scheme" content="dark light">
<meta name="theme-color" content="#1a1325" media="(prefers-color-scheme: dark)">
<meta name="theme-color" content="#f7f4fb" media="(prefers-color-scheme: light)">
<link rel="icon" href="nimbot-icon-cream.svg" media="(prefers-color-scheme: dark)">
<link rel="icon" href="nimbot-icon-dark.svg" media="(prefers-color-scheme: light)">
<link rel="preload" href="NotoSans-Regular-latin.woff" as="font" type="font/woff" crossorigin>
<link rel="preload" href="NotoSans-Bold-latin.woff" as="font" type="font/woff" crossorigin>
<style>
$style</style>
<script defer src="roller.js"></script>
</head>
<body>
<a class="skip" href="#guide">Skip to the guide</a>
<header>
<picture>
<source srcset="nimbot-lockup-dark.svg" media="(prefers-color-scheme: light)">
<img src="nimbot-lockup-cream.svg" alt="nimbot" width="2250" height="825">
</picture>
</header>
<nav aria-label="Contents">
<details>
<summary>Contents</summary>
$contents</details>
</nav>
<main id="guide">
$guide</main>
</body>
</html>
"""

when isMainModule:
  let md = readFile("docs/user-guide.md")
  let title = md.splitLines[0].strip(chars = {'#', ' '})
  let page = guideHtml(md)
  # The guide's own first sentence, for search results and link previews.
  let start = page.find("<p>") + "<p>".len
  let about = page[start .. page.find(". ", start)]
  createDir(Out / "dice")
  writeFile(Out / "index.html", Shell % [
    "title", title, "about", about, "url", Url,
    "style", readFile("apps/guide/style.css"),
    "contents", contentsHtml(md), "guide", page])
  for f in Assets: copyFileToDir(f, Out)
  for f in walkFiles("bin/emoji/*.png"): copyFileToDir(f, Out / "dice")
