#import "./colors.typ": *
#import "packages.typ": *

#let textbox(content) = rect(
  width: 100%,
  stroke: hszg-green + 2pt,
  fill: hszg-green.lighten(80%),
  inset: 15pt,
)[#content]

#let textboxWithHeader(header: content, content) = [
  #textbox[
    #place(
      top + left,
      dx: 0pt,
      dy: -30pt,
      rect(
        stroke: hszg-green + 2pt,
        fill: background,
        inset: 10pt,
      )[
        #text(weight: "bold", fill: hszg-green)[#header]
      ]
    )
    #content
  ]
]

#let fletcher-diagram = touying-reduce.with(fletcher)
#let cetz-canvas = touying-reduce.with(cetz)
