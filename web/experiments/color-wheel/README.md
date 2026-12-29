# Color wheel

A color picker tried for wallpaper.fyi in December 2026 and set aside. The site keeps its strip of hues and its square. The strip took a little of the ring's color. Nothing in `src` imports this folder, and the site's build leaves it out.

    cd web && npm run dev

Then open `/experiments/color-wheel/`.

- The disc holds one hue: lighter going up, and more chroma going right, up to the most P3 holds. Its purest color is at the middle of its right edge.
- The ring holds the hues. It turns to bring one to the fixed dot beside that purest color, by a drag, a press, a scroll over the wheel, or the arrow keys.

`wheel.ts` is the math, `wheel.test.ts` checks it with the site's tests, and `main.ts` is the page.

## Tried

- The ring in one lightness and chroma, as the site's strip was (`VIVID` at 0 in `main.ts`), and in each hue's purest color (1), which was too saturated. It is halfway, at 0.5.
- The ring still and the disc turning, so the purest color was beside its hue. White then went to the bottom for the teals.

Commit [`2233e74`](https://github.com/arfct/wallpaper/commit/2233e74) has the wheel in the site's editor.
