## The guide page: the guide's own words, and rolls the reader can run.

import std/[sequtils, strutils, unittest]
import nimdice
import ../apps/guide/html

let
  guide = readFile("docs/user-guide.md")
  page = guideHtml(guide)

proc plain(html: string): string =
  ## The text a reader sees, without spaces and line breaks.
  var inTag = false
  for c in html:
    if c == '<': inTag = true
    elif c == '>': inTag = false
    elif not inTag and c notin Whitespace: result.add c
  result.multiReplace(("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""),
                      ("&amp;", "&"))

proc plainMarkdown(md: string): string =
  var fenced = false
  for line in md.splitLines:
    if line.startsWith("```"):
      fenced = not fenced
      continue
    var text = line
    if not fenced:
      if text.startsWith("|"):
        if text.allCharsInSet({'|', '-', ' '}): continue
        text = text.replace("|")
      elif text.startsWith("- "): text = text[2 .. ^1]
      elif text.startsWith("#"): text = text.strip(trailing = false, chars = {'#'})
      while (let at = text.find("](http"); at >= 0):
        let open = text.rfind('[', 0, at)
        text = text[0 ..< open] & text[open + 1 ..< at] &
               text[text.find(')', at) + 1 .. ^1]
      text = text.multiReplace(("**", ""), ("`", ""))
    # In a result the dice are images and the button has no brackets.
    else: text = text.multiReplace(("[dice]", ""), ("[Roll again]", "Roll again"))
    result.add text.filterIt(it notin Whitespace).join

proc between(s, a, b: string): seq[string] =
  ## Every stretch of `s` between an `a` and the next `b`.
  var i = s.find(a)
  while i >= 0:
    let start = i + a.len
    let stop = s.find(b, start)
    result.add s[start ..< stop]
    i = s.find(a, stop)

test "the page holds every character of the guide, in order":
  check page.plain == guide.plainMarkdown

test "words keep their spaces, and code blocks their layout":
  check "use them in any server/DMs/group chats." in page
  check "<strong>Checks:</strong> a d20 is" in page
  check "Rounds down on division." in page
  check guideHtml("```\na  b\n  c\n```\n") ==
    "<pre><code>a  b\n  c</code></pre>\n"

test "the guide's sample result is one the bot can send, drawn as its message":
  let card = page.between("""<dl class="card explained crit">""", "</dl>")
  check card.len == 1
  check card[0].between("src=\"dice/", ".png\" alt=") ==
    @["d6_6_crit", "d6_4", "d6_2_drop", "d6_4", "d6_4"]
  check card[0].between(" alt=\"", "\"") == @["6", "4", "2", "4", "4"]
  check """<dt class="small">2d6 adv vic · [<b>6</b>, 4, <s>2</s>, 4, 4]</dt>""" in card[0]
  check """<dt class="total">Total 18</dt><dd>result of the roll</dd>""" in card[0]
  check """<span class="again">Roll again</span></dt><dd></dd>""" in card[0]
  # advantage always drops a die, so this one cannot be rolled
  expect ValueError:
    discard guideHtml("```\n[dice]\nTotal 18\n★ CRIT\n" &
      "2d6 adv vic · [6, 4, 2, 6]\n[Roll again]\n```\n")

test "the guide's error is the bot's own, drawn as its message":
  var rng = initRng(1)
  let said = runCommand("/roll 2d", rng).blocks[0].markdown.splitLines
  check said[1 .. 2].join("\n") & "\n" & said[4] in guide.replace("\r", "")
  check """<div class="card miss"><pre><code>2d
  ^</code></pre>
<p>expected a number of sides after 'd'</p></div>""" in page

test "links go where the guide sends them":
  check """<a href="https://nimblerpg.com/">Nimble</a>""" in page

test "every contents entry leads to its own heading":
  let ids = page.between(" id=\"", "\"")
  let links = contentsHtml(guide).between("href=\"#", "\"")
  check ids.len == ids.deduplicate.len
  check links == ids[1 .. ^1]  # the page title is not an entry
  check links.len == 16

test "headings that look alike get links of their own":
  let ids = guideHtml("## Step 1\n## Step\n## Step\n").between(" id=\"", "\"")
  check ids.deduplicate.len == 3

test "a space after a code block's last line does not keep it open":
  check guideHtml("```\na\n``` \nb\n") == "<pre><code>a</code></pre>\n<p>b</p>\n"

test "the page's description is the first sentence, without markup":
  check page.firstSentence == "nimbot is a dice roller for Discord."
  check guideHtml("# t\nA **bold**\n[link](https://y.z) \"q\".\nMore. End.\n")
    .firstSentence == "A bold link &quot;q&quot;."
  check guideHtml("One line\n").firstSentence == "One line"

test "each table of rolls gets a roller on its first example":
  check page.count("<table>") == 5
  check page.between("""<div class="roller" """, ">") == @[
    """data-command="roll" data-dice="d20"""",
    """data-command="roll" data-dice="2d20k"""",
    """data-command="roll" data-dice="d20+5 vs 15"""",
    """data-command="nimroll" data-dice="2d6 adv""""]

test "a section's roller closes it, and answers the examples in its text":
  let html = guideHtml("## A\nTry `2d6`.\n\n|x|\n|---|\n|`d6`|\n\nOr `d8`.\n## B\n`d4`\n")
  let sections = html.between("<section>", "</section>")
  check sections.len == 2
  check sections[0].strip.endsWith(
    """<div class="roller" data-command="roll" data-dice="d6"></div>""")
  check sections[0].between("data-dice=\"", "\"") == @["2d6", "d6", "d8", "d6"]
  check "<button" notin sections[1]  # nothing there could answer it
  for text in ["(d8+2)*2", "2d6adv + d4", "2d6 adv2 dis", "2d6+2d4 adv"]:
    checkpoint text
    check "data-dice=\"" & text & "\"" in page

test "an example says when it needs a Nimble command":
  check exampleRoll("2d6adv + d4") == ("nimroll", "2d6adv + d4")
  check exampleRoll("2d6 + d4") == ("roll", "2d6 + d4")
  check """data-dice="2d6 vic" data-command="nimroll"""" in page
  check """data-dice="4d6dl">""" in page

test "the examples in the tables can be rolled":
  let examples = page.between("data-dice=\"", "\"")
  for e in ["d100", "dF", "d88", "d34", "4d6k3", "d10e9", "6d10s8f1",
            "4d6dl x6", "2d6[fire] + 1d4[cold]", "2d6 dis3", "2d6 nomiss",
            "atk 2d20"]:
    checkpoint e
    check e in examples
  # buttons stay off until the script that answers them has loaded
  check page.count("<button ") == page.count("disabled data-dice")

test "a comma never starts a line on its own":
  check "</button>,</span> <span" in page  # d3, d5
  check "</button>," notin page.replace("</button>,</span>")

test "a spelling on its own is not a roll":
  for code in ["k", "eN", "vs N", "[text]", "/nroll", "any size"]:
    checkpoint code
    check exampleRoll(code).dice == ""

test "what is typed in the guide is never markup":
  check guideHtml("a `<b>` & \"c\"\n") ==
    "<p>a <code>&lt;b&gt;</code> &amp; &quot;c&quot;</p>\n"

test "markdown the page cannot draw stops the build":
  for md in ["> quote", "1. one", "<b>bold</b>", "![x](https://y.z)",
             "    indented", "a ** b", "a ` b", "#### deep", "```\nopen",
             "|a|b|\n|---|---|\n|1|", "[x](javascript:y)", "a\n---",
             "- a\n  - b", "* star", "#1 tip: roll", "[x](https://y.z/a_(b))",
             "[x](https://y.z \"title\")", "- a\n  ```\n  b\n  ```",
             "- a\n  | b |", "1) one", "+ one", "_soft_", "~~old~~",
             "two  \nlines", "two\\\nlines", "``4d6``", "- 1. one", "- "]:
    checkpoint md
    expect ValueError: discard guideHtml(md)
