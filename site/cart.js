const frame = document.querySelector(".screen")
const pad = document.querySelector(".pad")

document.querySelector(".restart").addEventListener("click", () => {
  frame.src = frame.src
})

document.querySelector(".fullscreen").addEventListener("click", () => {
  frame.requestFullscreen()
})

document.querySelector(".show-pad").addEventListener("click", () => {
  pad.hidden = !pad.hidden
})