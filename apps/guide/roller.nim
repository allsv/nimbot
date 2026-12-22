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
proc first(host: Node, query: cstring): Element {.
  importjs: "#.querySelector(#)".}
proc examples(host: Node): seq[Element] {.
  importjs: "Array.from(#.previousElementSibling.querySelectorAll('button'))".}
proc keepInView(host: Node) {.
  importjs: "#.scrollIntoView({block: 'nearest'})".}

var rng = initRng(seed())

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
              if d.face == "":
                tSpan(class = "chip " & States[d.state],
                      style = "--i:" & $i):
                  {d.text}
              else:
                tImg(src = "dice/" & emojiName(d.face, d.state) & ".png",
                     alt = d.text, width = "44", height = "44",
                     style = "--i:" & $i)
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
    tDiv(class = "result", role = "status")

proc mount(host: Element) =
  ## Fills one roller and switches on the examples in the table above it.
  host.appendChild form($host.getAttribute("data-command"),
                        $host.getAttribute("data-dice"))
  let box = host.first("[name=dice]")
  box.setAttribute("spellcheck", "false")  # HappyX drops a "false"

  proc roll() =
    let line = "/" & $host.first("[name=command]:checked").value & " " &
               $box.value
    host.first(".result").show card(runCommand(line, rng))

  host.first("form").addEventListener("submit", proc(e: Event) =
    e.preventDefault()
    roll())
  for button in host.examples:
    button.disabled = false
    button.addEventListener("click", proc(e: Event) =
      # not `button`: every handler made in this loop shares it
      box.value = e.currentTarget.Element.getAttribute("data-dice")
      roll()
      host.keepInView())
  roll()

for host in document.querySelectorAll(".roller"): mount(host)
