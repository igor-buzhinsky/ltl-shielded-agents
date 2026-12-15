// Shield-in-the-loop training of an LLM agent: the overview diagram of the README.
#import "@preview/cetz:0.4.2"

#set page(width: auto, height: auto, margin: 12pt, fill: white)
#set text(font: "Noto Sans", size: 11pt)

#let blue = rgb("#2f5d8a")
#let red = rgb("#b03a2e")
#let green = rgb("#2e7d4f")
#let grey = rgb("#555555")

#cetz.canvas(length: 1cm, {
  import cetz.draw: *

  let box(pos, name, title, sub, col) = {
    rect(
      (pos.at(0) - 1.9, pos.at(1) - 0.75), (pos.at(0) + 1.9, pos.at(1) + 0.75),
      name: name, radius: 0.15, stroke: 1.2pt + col, fill: col.lighten(90%),
    )
    content((pos.at(0), pos.at(1) + 0.2), text(weight: "bold", fill: col, title))
    content((pos.at(0), pos.at(1) - 0.28), text(size: 8.5pt, fill: grey, sub))
  }

  box((0, 0), "agent", "LLM agent", "trained with RL", blue)
  box((6.8, 0), "shield", "Shield", "temporal-logic monitor", red)
  box((13.6, 0), "env", "Environment", "tools, database", green)

  let arr(col) = (end: ">", fill: col, stroke: (paint: col, dash: "solid"), scale: 0.8)

  // Tool call and allowed call.
  line((1.9, 0.3), (4.9, 0.3), mark: arr(black), stroke: 1pt)
  content((3.4, 0.62), text(size: 9pt, "tool call"))
  line((8.7, 0.3), (11.7, 0.3), mark: arr(green), stroke: 1pt + green)
  content((10.2, 0.62), text(size: 9pt, fill: green, "allowed"))

  // Blocked call: back to the agent with the reason.
  line((4.9, -0.3), (1.9, -0.3), mark: arr(red), stroke: 1pt + red)
  content((3.4, -0.65), text(size: 9pt, fill: red, [blocked + reason]))

  // Tool result: from the environment back to the agent.
  line((13.6, -0.75), (13.6, -1.6), (0, -1.6), (0, -0.75), mark: arr(grey), stroke: 1pt + grey)
  content((6.8, -1.88), text(size: 9pt, fill: grey, "tool result"))

  // Specification feeding the shield.
  content((6.8, 1.44), align(center, text(size: 9pt, fill: grey, [rules in temporal logic,\ for example "verify the customer before a refund"])), anchor: "south")
  line((6.8, 1.39), (6.8, 0.78), mark: arr(grey), stroke: (paint: grey, thickness: 0.8pt, dash: "dashed"))
})
