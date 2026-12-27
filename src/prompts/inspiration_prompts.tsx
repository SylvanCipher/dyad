import {
  Binary,
  Clock,
  EyeOff,
  FileLock2,
  Gift,
  Hash,
  KeyRound,
  Lock,
  Palette,
  Puzzle,
  QrCode,
  Radio,
  Search,
  ShieldCheck,
  Ticket,
  Timer,
} from "lucide-react";

// Starter ideas for the Cipher home screen: a mix of codes, secrets, privacy
// and smart tools. Each one is a full prompt the user can send as-is.
export const INSPIRATION_PROMPTS = [
  {
    icon: <Lock className="size-5" />,
    label: "Secret message encoder",
    prompt:
      "Build a secret message encoder where I write a note, lock it with a passphrase, and share a link or code that only opens when the same passphrase is entered.",
  },
  {
    icon: <KeyRound className="size-5" />,
    label: "Password strength lab",
    prompt:
      "Build a password strength lab that scores passphrases as I type, shows what to improve, and suggests strong memorable passwords I can copy.",
  },
  {
    icon: <Puzzle className="size-5" />,
    label: "Daily cipher puzzle",
    prompt:
      "Build a daily cipher puzzle game with a new coded message every day, hints, a streak counter, and a shareable result card.",
  },
  {
    icon: <ShieldCheck className="size-5" />,
    label: "Private notes vault",
    prompt:
      "Build a private notes vault that locks itself behind a PIN, groups notes with tags, and searches as I type.",
  },
  {
    icon: <QrCode className="size-5" />,
    label: "QR invite maker",
    prompt:
      "Build a QR invite maker where I design an event page and get a scannable code that opens it, plus an RSVP list.",
  },
  {
    icon: <Gift className="size-5" />,
    label: "Secret Santa draw",
    prompt:
      "Build a Secret Santa draw where I add names and wish lists, and each person gets a private link that shows their match.",
  },
  {
    icon: <Search className="size-5" />,
    label: "Scavenger hunt builder",
    prompt:
      "Build a scavenger hunt app with riddle clues, photo checkpoints, a countdown timer, and a live team leaderboard.",
  },
  {
    icon: <Radio className="size-5" />,
    label: "Morse code trainer",
    prompt:
      "Build a Morse code trainer with tapping practice, sound playback, daily challenges, and progress stats.",
  },
  {
    icon: <Binary className="size-5" />,
    label: "Encode and decode studio",
    prompt:
      "Build an encode and decode studio for Base64, hex, URL, and Morse code with live preview and one-click copy.",
  },
  {
    icon: <Ticket className="size-5" />,
    label: "Codes and coupons wallet",
    prompt:
      "Build a wallet for gift cards, loyalty codes, and coupons that shows each code at full brightness and reminds me before it expires.",
  },
  {
    icon: <FileLock2 className="size-5" />,
    label: "Document expiry tracker",
    prompt:
      "Build a document expiry tracker for passports, licenses, and warranties with renewal reminders and a clean timeline.",
  },
  {
    icon: <Palette className="size-5" />,
    label: "Cipher art generator",
    prompt:
      "Build a cipher art generator that turns any phrase into a symmetric patterned poster I can download as a PNG.",
  },
  {
    icon: <Timer className="size-5" />,
    label: "Escape room puzzle maker",
    prompt:
      "Build an escape room puzzle builder where I chain locks, riddles, and hidden keys into a timed game I can share with friends.",
  },
  {
    icon: <EyeOff className="size-5" />,
    label: "Anonymous feedback box",
    prompt:
      "Build an anonymous feedback box where people send honest notes, I reply in public threads, and nothing records who wrote what.",
  },
  {
    icon: <Hash className="size-5" />,
    label: "Secret word of the day",
    prompt:
      "Build a word of the day app with themed hints, a guess box, streaks, and a small archive of past answers.",
  },
  {
    icon: <Clock className="size-5" />,
    label: "Time capsule locker",
    prompt:
      "Build a time capsule locker where I seal letters, photos, and predictions that unlock automatically on a future date.",
  },
];
