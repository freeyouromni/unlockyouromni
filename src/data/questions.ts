// Used by the page, its structured data and llms.txt.
export const questions = [
  [
    "Can I use my Target Omni with Autodarts?",
    "Yes. Out of the box the Omni only works with DartCounter. Free Your Omni switches it over to Autodarts, using the ring and cameras you already have.",
  ],
  [
    "I’m not good with computers. Can I do this?",
    "Yes. You copy one line, paste it into an app that’s already on your computer, and press return. The steps above show you exactly which keys to press.",
  ],
  [
    "Can I go back to DartCounter?",
    "Yes, as often as you like. Open your switch page and tap DartCounter. If you want to stop using Free Your Omni altogether, paste the undo line instead.",
  ],
  [
    "Will it break my Omni?",
    "It isn’t meant to change anything for good. Nothing is deleted, and if something looks off, you can run undo. It isn’t made by Target though, so you do it at your own risk.",
  ],
  [
    "Is it safe to paste something I don’t understand?",
    "It’s smart to ask. Everything it does is public, so you, or a friend who knows computers, can read it first.",
  ],
  [
    "Do I need to open it up or buy anything?",
    "No. No screwdriver, no extra cameras, no new parts. The Raspberry Pi is already inside. You just need a Mac or Windows computer on the same Wi-Fi.",
  ],
  ["What does it cost?", "Free Your Omni is free. Autodarts is a separate service with its own account."],
  ["Is this allowed?", "It’s your Omni. You paid for it, so you can choose what you use it with."],
  [
    "Will I still get updates from Target?",
    "Not while it’s unlocked. We pause them, so an update can’t lock your Omni again. That means no new features or fixes from Target until you run undo, which turns them back on.",
  ],
] as const;
