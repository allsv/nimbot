## The dice rollers on the guide page: nimdice running in the reader's
## browser, its results drawn as the bot's messages.

import std/[sequtils, strutils]
import happyx
import nimdice except Node
import ../enby/markdown
import ../nimbot/emojis

const
  Names = ["roll", "nimroll", "nimraw"]
  Accents: array[Accent, string] = ["", "crit", "miss", "pass", "fail"]
  States: array[DieState, string] = ["", "crit", "miss", "dropped"]
  Lines: array[LineStyle, string] = ["", "total", "small", ""]

proc seed(): uint64 {.
  importjs: "crypto.getRandomValues(new BigUint64Array(1))[0]@".}
proc show(host, child: Node) {.importjs: "#.replaceChildren(#)".}
proc swapFor(old, fresh: Node) {.importjs: "#.replaceWith(#)".}
proc first(host: Node, query: cstring): Element {.
  importjs: "#.querySelector(#)".}
proc examples(section: Node): seq[Element] {.
  importjs: "Array.from(#.querySelectorAll('button[data-dice]'))".}
proc whenDrawn(card: Node, then: proc()) {.importjs: """
  Promise.race([
    Promise.allSettled(Array.from(#.querySelectorAll('img'), i => i.decode())),
    new Promise(done => setTimeout(done, 600))]).then(#)""".}
  ## Waits for the dice images, but never long.
proc keepInView(host: Node) {.
  importjs: "#.scrollIntoView({block: 'nearest'})".}
proc top(host: Node): float {.importjs: "#.getBoundingClientRect().top".}
proc slideFrom(host: Node, distance: float) {.
  importjs: "#.style.setProperty('--from', # + 'px')".}
proc fitsBeside(host: Node): bool {.
  importjs: "(#.offsetHeight < innerHeight * 0.45)".}
proc toggle(host: Node, class: cstring, on: bool) {.
  importjs: "#.classList.toggle(#, #)".}
proc reserve(section, host: Node) {.
  importjs: "#.style.setProperty('--tray', #.offsetHeight + 'px')".}
  ## Tells the section how much of the screen's foot its roller covers.

var
  rng = initRng(seed())
  tumble = initRng(seed())  # how the dice fall; it never touches a result

func symbols(text: string): string =
  ## ✖ and ★ as text: some phones draw them as emojis otherwise.
  text.multiReplace(("✖", "✖\uFE0E"), ("★", "★\uFE0E"))

proc card(m: Message): TagRef =
  ## The message as Discord shows it, without the "Roll again" button: the
  ## roller has its own.
  buildHtml:
    tDiv(class = "card " & Accents[m.accent]):
      for blk in m.blocks:
        if blk.kind == bkSeparator:
          tHr
        if blk.dice.len > 0:
          tDiv(class = "faces"):
            for i, d in blk.dice:
              tSpan(class = "die " & States[d.state], style = "--i:" & $min(i, 5) &
                    ";--turn:" & $(tumble.roll(90) - 45) & "deg"):
                if d.face == "":
                  tSpan(class = "chip"):
                    {d.text}
                else:
                  tImg(src = "dice/" & emojiName(d.face, d.state) & ".png",
                       alt = d.text, width = "44", height = "44")
                  if d.state == dsDropped:  # it lands whole, then is cut
                    tImg(src = "dice/" & emojiName(d.face, dsNeutral) & ".png",
                         alt = "", width = "44", height = "44", class = "whole")
            if blk.more > 0:
              tSpan(class = "small"):
                {"+" & $blk.more & " more"}
        if blk.markdown.startsWith("```"):
          tPre:
            {parseBlock(blk.markdown).filterIt(it[0] == lsCode)
              .mapIt(it[1][0].text).join("\n")}
        for (style, spans) in parseBlock(blk.markdown):
          if style != lsCode:
            tP(class = Lines[style]):
              for s in spans:
                if s.strike:
                  tS:
                    {symbols(s.text)}
                elif s.bold:
                  tB:
                    {symbols(s.text)}
                else:
                  tSpan:
                    {symbols(s.text)}

proc form(command, dice: string): TagRef =
  buildHtml:
    tDiv(class = "tray"):
      tForm:
        tFieldset:
          tLegend(class = "hidden"):
            "Command"
          for name in Names:
            tLabel:
              tInput("type" = "radio", name = "command", value = name,
                     checked = $(name == command))
              tSpan:
                {"/" & name}
        tLabel(class = "dice"):
          tSpan:
            {DiceOption}
          tInput(name = "dice", value = dice, autocomplete = "off",
                 autocapitalize = "off", autocorrect = "off",
                 enterkeyhint = "go")
        tButton("type" = "submit"):
          "Roll"
      tDiv(class = "result")

proc chipFor(img: Element): Element =
  ## The die as a number, when its image cannot load.
  result = document.createElement("span")
  result.class = if img.class == "whole": "" else: "chip"
  result.textContent = img.getAttribute("alt")

proc mount(host: Element) =
  ## Fills one roller and switches on the examples in its section.
  let section = host.parentNode
  host.appendChild form($host.getAttribute("data-command"),
                        $host.getAttribute("data-dice"))
  let box = host.first("[name=dice]")
  box.setAttribute("spellcheck", "false")  # HappyX drops a "false"

  let output = host.first(".result")
  var latest = 0

  proc command(): cstring = host.first("[name=command]:checked").value

  proc markExample() =
    ## Shows which example is in the box.
    for button in section.examples:
      if button.getAttribute("data-dice") == box.value:
        button.setAttribute("aria-current", "true")
      else: button.removeAttribute("aria-current")

  proc roll(example: Element = nil, byReader = true) =
    let next = card(runCommand("/" & $command() & " " & $box.value, rng))
    for img in next.querySelectorAll("img"):
      img.addEventListener("error", proc(e: Event) =
        e.target.Element.swapFor chipFor(e.target.Element))
    markExample()
    inc latest
    let mine = latest
    next.whenDrawn(proc() =
      if mine != latest: return  # a newer roll is on its way
      let before = host.top
      output.show next
      if byReader:
        # The roller comes to the example, so the page can stay where it is;
        # a result too tall to leave room for the table stays below it.
        let beside = host.fitsBeside
        if example != nil or not beside: host.toggle("docked", beside)
        let risen = before - host.top
        host.slideFrom risen
        host.toggle("arriving", risen > 1)
        section.reserve host
        (if example != nil and beside: example else: host).keepInView()
      # Read aloud from the reader's own first roll on, not at page load.
      output.setAttribute("role", "status"))

  host.first("form").addEventListener("submit", proc(e: Event) =
    e.preventDefault()
    roll())
  host.first("fieldset").addEventListener("change", proc(e: Event) = roll())
  box.addEventListener("input", proc(e: Event) = markExample())
  for button in section.examples:
    button.disabled = false
    button.addEventListener("click", proc(e: Event) =
      # not `button`: every handler made in this loop shares it
      let example = e.currentTarget.Element
      box.value = example.getAttribute("data-dice")
      if example.hasAttribute("data-command") and command() == "roll":
        host.first("[value=nimroll]").checked = true
      roll(example))
  roll(byReader = false)

for host in document.querySelectorAll(".roller"): mount(host)

let contents = document.querySelector("nav details")
for link in contents.querySelectorAll("a"):
  link.addEventListener("click", proc(e: Event) = contents.removeAttribute("open"))
