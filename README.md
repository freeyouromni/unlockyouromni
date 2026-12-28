<p align="center">
  <a href="https://freeyouromni.com">
    <img src=".github/hero.webp" width="760" alt="A dartboard with the Target Omni, a black ring on four arms, mounted over it">
  </a>
</p>

# Free Your Omni

Out of the box, your Target Omni only works with DartCounter. Free Your Omni adds Autodarts in about a minute, and lets you swap between them whenever you like. It’s free, and you don’t need to be good with computers.

There’s a guide with pictures at **[freeyouromni.com](https://freeyouromni.com)**.

## How to use it

You’ll need a Mac or Windows computer on the same Wi-Fi as your Omni.

### Mac

1. Hold <kbd>⌘</kbd> and press <kbd>space</kbd>, type **Terminal**, then press <kbd>return</kbd>.
2. Copy this line, paste it into Terminal and press <kbd>return</kbd>:

   ```sh
   curl -fsSL https://freeyouromni.com/go.sh | sh
   ```

3. Open the link it gives you, sign in to Autodarts and add your board.

### Windows

1. Press the <kbd>Windows</kbd> key, type **PowerShell**, then press <kbd>Enter</kbd>.
2. Copy this line, paste it into PowerShell and press <kbd>Enter</kbd>:

   ```powershell
   irm https://freeyouromni.com/go.ps1 | iex
   ```

3. Open the link it gives you, sign in to Autodarts and add your board.

## Swap any time

You also get a link to your own switch page. Save it on your phone, tap DartCounter or Autodarts, and your Omni swaps over in a few seconds. It works on anything on your Wi-Fi.

## How it works

Your Omni has a Raspberry Pi 4 inside, a computer about the size of a bank card. It runs a small program from Target that only works with DartCounter. The line you paste:

1. **Finds your Omni** on your Wi-Fi.
2. **Lets itself in** with the login every Omni already comes with.
3. **Flips the switch**, so Target’s program goes off and Autodarts comes on.

You don’t need to open it up or buy anything, and nothing gets deleted. Target’s updates are paused while it’s unlocked, so an update can’t lock it again.

## Undo

Selling it or sending it back? Paste this the same way. It takes Free Your Omni off, puts you back on DartCounter and turns Target’s updates back on.

**Mac**

```sh
curl -fsSL https://freeyouromni.com/undo.sh | sh
```

**Windows**

```powershell
irm https://freeyouromni.com/undo.ps1 | iex
```

## Good to know

This isn’t made by Target, so you use it at your own risk. Everything it does is in this repo, so you, or a friend who knows computers, can read it first.

Not affiliated with, endorsed by, or connected to Target Darts, DartCounter or Autodarts. Target, Omni, DartCounter and Autodarts are trademarks of their respective owners.
