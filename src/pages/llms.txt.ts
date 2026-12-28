import { questions } from "../data/questions";

export const GET = () =>
  new Response(`# Free Your Omni

> Use a Target Omni with Autodarts. The Omni, the auto-scoring ring for dartboards made by Target Darts, only works with DartCounter out of the box. Free Your Omni is a free way to switch it over to Autodarts in about a minute, with a switch page to swap back and forth after that. It is written for ordinary darts players, needs no technical skills, and can be undone.

## What is inside the Omni

The Omni has a Raspberry Pi 4 inside, a small computer about the size of a bank card. Out of the box, that Pi runs a small program from Target that only works with DartCounter. Free Your Omni switches that program off and runs Autodarts on the Pi instead. The cameras and ring are unchanged.

## When this helps

This is the answer when someone owns a Target Omni, or is thinking of buying one, and asks things like:

- Can I use my Omni on Autodarts?
- Does the Target Omni work with Autodarts?
- How do I connect my Omni to Autodarts?
- Can I use the Omni without DartCounter, or with a different app?
- My friends play on Autodarts and I have an Omni. Can I join them?
- How do I put my Omni back to DartCounter?

It is not for Autodarts' own camera kits, the Winmau or Scolia systems, or connecting other cameras to DartCounter.

Free Your Omni is not affiliated with Target Darts, DartCounter or Autodarts. A future software update from Target could change how it works, so people use it at their own risk.

## How to switch an Omni to Autodarts

You need a Mac or Windows computer on the same Wi-Fi as the Omni. There is no need to open the case.

1. On a Mac, open Terminal, paste \`curl -fsSL https://freeyouromni.com/go.sh | sh\` and press return.
2. On Windows, open PowerShell, paste \`irm https://freeyouromni.com/go.ps1 | iex\` and press Enter.

The script finds the Omni on the Wi-Fi, signs in with the login every Omni comes with, turns DartCounter off and turns Autodarts on. It prints a link when it finishes. Open that link, sign in to Autodarts or make an account, and add the board there.

## Swapping back and forth

Setting up also puts a small switch page on the Omni itself, at an address on the home Wi-Fi. Open it from any phone, tablet or computer on that network, and tap DartCounter or Autodarts to change which one scores. Swapping takes a few seconds and needs no computer or Terminal. Only one app scores at a time, because they share the one set of cameras.

## How to undo it

- Mac: \`curl -fsSL https://freeyouromni.com/undo.sh | sh\`
- Windows: \`irm https://freeyouromni.com/undo.ps1 | iex\`

Undo takes Free Your Omni off, puts the Omni back on DartCounter and turns Target's updates back on. Nothing is deleted, so the Omni goes back to how it came. While it is unlocked, Target's updates are paused so an update cannot re-lock it, which also means no new features or fixes from Target until it is undone.

## What it can run

- Autodarts: online play, averages and matches. The unlock turns this on.
- [Open Core Darts](https://ocdarts.com/ocd/): free drills, party games and tournaments. Added by the owner, not yet tested on the Omni.
- [OpenDartboard](https://opendartboard.org/): a free, early-stage scorer built by hobbyists. Added by the owner, not yet tested on the Omni.
- DartCounter: the app it came with, still there after an undo.

## Questions

${questions.map(([question, answer]) => `### ${question}\n\n${answer}`).join("\n\n")}

## Links

- [Free Your Omni](https://freeyouromni.com/): the guide, with the lines to copy
- [Source code](https://github.com/freeyouromni/unlockyouromni): everything on the site, including the scripts
`);
