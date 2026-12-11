# Security, Simplified

A plain-language overview of how IDWallet protects your data. It explains the ideas, not the APIs. For the exact implementation, see [Security.md](Security.md).

## In one sentence

Your cards live in an encrypted database file, and the key that opens it is never saved anywhere. The app rebuilds it from two secrets whenever it needs it, and one of those secrets can only be recovered after you pass Face ID, Touch ID or your passcode.

## What is protected

Everything you store (cards, their fields and their photos, a passport's extra pages, and the app's settings, such as how the wallet shows your cards) lives in one encrypted database, `user_db.sqlite`, together with the journal files SQLite keeps beside it. It is encrypted with SQLCipher, an encrypted variant of SQLite. Without the right 256-bit key the file is unreadable.

There is a second database, `master_db.sqlite`, which is not encrypted. It holds no card data. It is the always-open "host" that the encrypted database plugs into while the app is unlocked.

## The key is built, not stored

The app keeps two ingredients and mixes them (using HKDF, a standard key-derivation function) every time it needs the database key:

```
Face ID / Touch ID / passcode
        │
        ▼
 Secure Enclave ──► Factor A ──┐
                               ├──► HKDF ──► database key ──► opens user_db.sqlite
 Keychain ────────► Factor B ──┘
```

| Ingredient | What it is | Where it lives | How the app gets it |
|---|---|---|---|
| Factor A | Random 32 bytes | Keychain, in encrypted form only | The Secure Enclave decrypts it after you authenticate |
| Factor B | Random 32 bytes | Keychain | Read silently, no prompt |
| Database ID | Random 32 bytes, not secret | Keychain | Read silently; mixed in as a salt |

Both factors are required. Either one alone is useless.

### Factor A: the "it's you" factor

The Secure Enclave is a separate processor inside the device. It holds private keys that can never leave it; not even the app can read them. The app can only ask the Enclave to *use* its key, and the Enclave first asks you to authenticate.

The app makes Factor A together with a new database, encrypts it with the Enclave's public key, and stores only the encrypted copy. Getting Factor A back means asking the Enclave to decrypt it, and that is what shows the Face ID prompt.

### Factor B: the "this device" factor

Factor B sits in the Keychain marked *this device only, when unlocked*. It does not move to another device through backups, and it cannot be read while the device is locked. Like every key, it is made only together with a new database, never later to fill a gap. It needs no prompt because the app reads it several times during a session (see below).

## Locked and unlocked

The app is in one of two states, Locked or Unlocked. While it locks, it passes through a brief in-between state, which a failed disconnect can make last longer (see [Locking](#locking)).

**Locked**: at launch, and once a lock has finished: after you tap Lock, when the app locks itself (see [Locking on its own](#locking-on-its-own)), and after an unlock that fails partway.
- The lock screen shows a stack of grey placeholder cards. It looks the same for everyone and reveals nothing about your cards, not even how many there are, whether you view them as a stack, a grid or a list, or whether you group them by type.
- Factor A is not in memory.
- The encrypted database is not connected.
- The key cannot be built.

**Unlocked**: after you authenticate.
- Factor A is kept in memory.
- The encrypted database is connected.
- The key is built on demand, used, and released.

### Unlocking

1. You turn the lock or tap the unlock button. The button says which method will be asked for: Face ID, Touch ID, Optic ID, or your passcode when biometrics are not set up.
2. The Secure Enclave asks for Face ID, Touch ID or your passcode, then decrypts Factor A.
3. The app keeps Factor A in memory for the rest of the session. If the app was unlocked from another window while you authenticated, or is locking by then, it throws away the Factor A it just got instead.
4. The app reads Factor B, mixes both into the database key, and uses it to connect ("attach") the encrypted database. Connecting checks the key: with a wrong key it fails, and nothing is connected.
5. The app releases its copy of the finished key. Only Factor A stays.

The first time, there is no lock screen. After onboarding, a page says how the wallet is protected and, with Face ID, asks you to allow the app to use it when iOS asks. Its button, such as "Create Wallet with Face ID", makes the keys and the empty wallet, runs the same unlock, and opens the wallet. If the iPhone has no passcode, the page asks you to set one first and opens Settings, since Face ID, Touch ID and the passcode all need one. If you cancel, nothing is shown; if creating fails, the page says so and you can try again. A wallet transferred from another iPhone during onboarding opens straight from the "cards transferred" screen, without the lock screen.

You are prompted once per session. If anything fails after step 2, the app locks again straight away, so a failed unlock never leaves Factor A in memory. If disconnecting fails during that lock, the app stays in the in-between state on the lock screen: no key can be built, but the writing connection can still have the encrypted database connected. The next unlock disconnects it first, then asks you to authenticate.

If you cancel the prompt, or iOS cancels it, for example because you left the app, nothing is decrypted and the app stays locked. The lock turns back and you can try again, without the shake and the error vibration of a failed unlock.

If the keys on this iPhone can't open the database, because one is missing or they belong to another database, the lock screen says "Cards can't be opened" instead, and checks for a missing key before asking you to authenticate. It offers three ways on: transfer the cards from another iPhone, try again, or start a new wallet, which asks first and then deletes the cards and keys on this iPhone. Nothing is deleted without that question. Any other failure, Face ID or the passcode not getting through among them, reads "Couldn't unlock. Try again." and never offers to delete anything.

### Why rebuild the key instead of keeping it?

The database layer uses several connections: one for writing and several for reading. It opens new reading connections on its own, whenever it needs them, and each one needs the key. Instead of holding the finished key for the whole session, the app holds only Factor A and rebuilds the key each time a connection opens. This keeps the app's own copy of the key short-lived, and Factor A alone cannot open the database.

One caveat: SQLCipher has to keep key material inside each open connection so it can decrypt data. While the app is unlocked, key material therefore exists inside the database library. This design limits the app's own copies, not SQLCipher's. The same goes for the factors. When iOS hands Factor A or Factor B to the app, the app copies it into memory of its own, and later erases that copy with zeros, as it does a factor it throws away for being the wrong length. It cannot erase the copy iOS handed over: iOS hands the factors over in memory the app may only read, and offers no way to receive them into memory the app could erase.

### Locking

1. You tap Lock, or the app locks itself.
2. Factor A is overwritten with zeros right away. From this point no new key can be built. If a key is being built at that moment, this waits until it has read Factor A.
3. Every reading connection is thrown away.
4. The encrypted database is disconnected from the writing connection. Any read the writing connection left unfinished is stopped first, since it would make disconnecting fail.
5. The state becomes Locked.
6. If nothing is open over your cards, the lock screen comes back on top and your cards slide back into the placeholder stack as they turn grey. During this moment they cannot be tapped or read by VoiceOver, and the app switcher cover still applies. Then the app throws away the layer that holds everything you could see while unlocked. If anything is open over your cards (a card's own page opened from Grid or List, or still sliding in or out, a card shown full screen, the "Add a card" or "Edit card" screen, the scanner, the photo and file pickers, the Export screen with the share sheet over it, or Settings), the layer is thrown away at once, without the cards sliding back. Either way the keyboard closes and VoiceOver moves to the lock screen at the lock. When the app locks itself in the background, or you leave the app while the cards are sliding back, the layer is thrown away straight away too.

Step 3 matters because a connection is a database "attachment" on its own: one forgotten reading connection could still read your data. Throwing them all away guarantees none survive, and is safer than trying to disconnect each one. The database library waits for in-progress reads to finish before doing this. It happens before step 4, so the reading connections are gone even if disconnecting the writing connection fails, or if the lock is called off before it gets there.

If step 4 fails, the state does not become Locked. It stays in between: Factor A is already erased and no key can be built, the reading connections are gone, and your cards are taken off the screen with the lock screen shown, but the writing connection keeps the encrypted database connected, and with it the key material SQLCipher holds. The app does not keep retrying on its own, and iOS pauses it in that state. Step 4 is tried again when you come back: by the next unlock first, or by the next lock. Nothing the app does is known to make step 4 fail.

### Locking on its own

- **When you leave the app**, it locks after the time you choose under Auto-lock in Settings: immediately, after 10 seconds, 20 seconds or 1 minute, or never, the default. If you changed any setting before Never became the default, your wallet keeps 20 seconds, the old default, until you change Auto-lock. If you come back sooner, it stays unlocked; if you come back later, it locks as you return, even if iOS paused the app before it could lock. iOS only lets a backgrounded app run for a limited time, so if that time runs out first, the app locks then instead. If you leave while it is still unlocking, it locks at once and again 20 seconds later, so an unlock that finishes in the background does not stay open.
- **When the device locks**, the app locks immediately, unless Auto-lock is set to Never.
- **With Never**, the default, the app stays unlocked until you tap Lock or the app quits: you close it from the app switcher, iOS closes it, it crashes, or the iPhone restarts. Until then, anyone who gets into your unlocked iPhone can open your cards without Face ID, and the keys that open the database stay in the app's memory even while the iPhone is locked. The database on disk stays encrypted, and the app switcher still shows the cover. If you leave while it is still unlocking, it locks as with any other choice.
- There is no timeout while you are using the app.

## While the app is unlocked

- **App switcher**: when the app stops being active (you open the app switcher, pull down Control Center or Notification Center, or a system alert appears), a plain lock screen covers your cards. The app switcher and the snapshot iOS takes when you leave show that cover instead of your cards. The locked screen is not covered, since it shows nothing private, and neither is the Face ID prompt while unlocking, so you can watch the app open, nor the Face ID or passcode prompt when you send your cards to another iPhone, which covers a screen showing only how many cards will be sent. The moment while your cards slide back into the stack after locking is covered. If you open the app switcher or Control Center right after authenticating, while the app is still finishing the unlock, the cover goes up then, and your cards open under it. Only if you open one while the Face ID prompt is still going away can the live app switcher show your cards for that moment; the snapshot iOS takes when you leave never does. The cover appears instantly, so your cards never show through it, and fades away quickly once you are back in the app.
- **Typing**: the app offers only Apple's keyboard. Keyboards from other apps, such as Gboard or SwiftKey, are not available in it, so they never receive the card details you type.
- **Copying a card number or another detail** (expiry, security code, name, document number, dates, a passport's personal number and issuing authority, a driving licence's number, a vehicle registration's plate number, VIN, make, model, owner and issuing country, an other card's title and number, or a field you added and marked Copyable): the copied text disappears from the clipboard after the time you choose under Clear clipboard in Settings (1 minute unless you change it), even if the app is closed. It still reaches your other devices through Universal Clipboard during that time. The same expiry applies when you select text and use Copy or Cut while adding a card, including a new field's title and value. A new time applies from your next copy; what is already on the clipboard keeps the time it was copied with.
- **Exporting a card**: Export sends a card's photos, as images or a PDF, through the share sheet only. Only the photos leave, with the card's name, made from its details, as the file name; none of the other details leave. On a paper-sized PDF page or a combined image the card's corners are square, unless you turn on Rounded corners in Settings; in a PDF rounded corners are only hidden, and the whole photo is still inside. The export screen remembers the format, layout and page size you last chose, in the encrypted database with your other settings; it remembers nothing about the card or what you exported. A PDF at Original Size has a page per side, with nothing else on it. Each page is the size of its photo, or, when the front and back have the same shape, both are the smaller side's size, with the larger photo shrunk to fit and none of its detail removed. The preview is drawn in memory, and nothing is written until you tap Share. Share writes the files to the app's temporary folder, protected so they can only be read while your device is unlocked. It deletes them when the share sheet closes, when the export screen closes, when the app locks, and, if the app ended without locking (a crash, a force-quit, iOS closing it, or the phone turning off), the next time it starts. Cancelling something you opened from the share sheet, such as Save to Files, keeps the files until the share sheet itself closes, so you can still pick something else. Share can't be tapped again while it writes the files or while the share sheet is up, and the options can't be changed while it writes. Closing the export screen or locking the app while Share is writing opens no share sheet, and the files it was writing are deleted as soon as the writing ends, or the next time the app runs if iOS pauses it first. Where a copy goes from the share sheet (Photos, Files, Mail, Messages, a printer, another app) is your choice, and it stays there. Locking removes the export screen and the share sheet, with anything you had open in it. For a passport, you choose which pages go (the photo page alone unless you pick more), and only those pages' photos leave. A page exported as an image of its own is named with the passport's name and the page's name, so a name you gave a page, such as "Work visa", travels with it. If two pages would get the same file name, the later one gets a number, so neither replaces the other, and a line break or another control character in a name becomes a hyphen.
- **Adding a card**: Cardholder processes your card images in memory and reads their text on your device. Turning a photo, or editing it (Enhance, light, contrast, colour or sharpness), happens in memory too, and only the photo as you last saw it is saved. Saving stores the card’s images and details in Cardholder’s encrypted database. Any original you choose stays in Photos (including iCloud Photos) or Files, outside that database. Choosing from Files reads the original into memory without making an unencrypted copy in the app. The original stays unchanged, whether you save the card or cancel. A photo you remove or retake before saving is never saved in place of another. You can also type a payment card in with no photo: what you type is kept only in memory until you tap Save, and is then stored in the same encrypted database.

## Moving to another iPhone

Your cards are not in iCloud or in backups: the app asks iOS to leave its database folder out of backups, at every launch. A new iPhone set up from a backup starts with no cards. To move them, transfer them, from Settings › Transfer Cards, or from the first screen on the new iPhone.

1. The receiving iPhone shows a code. Behind it is a one-time key that exists only in that iPhone's memory, while the code is on screen.
2. The sending iPhone scans the code, asks you to confirm, and asks for Face ID or your passcode.
3. It copies your wallet into a file encrypted with a new random key, and locks that key with the one from the code. Your wallet's own keys never leave the iPhone.
4. You send the file, usually by AirDrop. AirDrop puts it in the Files app on the receiving iPhone, and you open it from there with Share, then Cardholder. Whoever holds the file without the receiving iPhone's memory can't open it, so it doesn't matter how it travels, and a copy left in Messages or Files, including the one AirDrop saved in Downloads, opens nowhere once the code is gone.
5. The receiving iPhone checks the file is whole and from the code it showed, checks the wallet inside is one this version of the app can read, and asks before importing. Importing replaces the cards on that iPhone with the ones received, archived ones included, under new keys made on that iPhone; the screen with the code already says so when that iPhone has cards.

The sending iPhone keeps its cards. Everything in the wallet goes, including archived cards and settings. The code doesn't name a device, so scan only a code shown by your own iPhone. If the receiving iPhone stops in the middle of an import, its old cards may already be gone; it says so the next time it opens, and you send the cards again.

## Who this is designed against

The app is built to keep your cards safe from someone who copies your phone's data without you opening the app for them: a locked phone, even if the copy is kept for a future way in, or an unlocked phone handed over without the app being opened.

It cannot protect you if you give someone your passcode, or open and unlock the app when they ask you to.

## What this protects against

- **A copied database file**, whether from a backup or from the device's storage: there is no key to open it.
- **Restoring your data to another device**: the database is left out of backups, and the Secure Enclave key and Factor B stay on the original device, so even a database restored some other way cannot be opened anywhere else.
- **A transfer file caught on its way**: it opens only on the iPhone that showed the code, while that code is on screen.
- **A copied encrypted Factor A**: only the Enclave on your device can decrypt it, and only after you authenticate.

## What it does not protect against

- **Someone who has your device and knows your passcode**: the passcode satisfies the prompt.
- **Malicious code running inside the app while it is unlocked**, such as debuggers, jailbreak tweaks or instrumentation tools: it can read whatever the app reads.
- **Anything shown on screen** while the app is open and unlocked, including screenshots you take yourself.
- **A copied card number or other detail while it is on the clipboard**, on this device and on your other devices.
- **Copies you export.** Once you share, save or print a card's photos, that copy is outside the app. Copy in the share sheet is the system's own: it puts the photos or the PDF on the clipboard, and the app sets no time limit on them. They stay there after the exported files are deleted, and even after the app is closed, and can stay until you copy something else. They can reach your other devices through Universal Clipboard. Locking the app does not clear them.
- **Vulnerabilities in iOS or the Secure Enclave itself.**

## Good to know

- **Reinstalling starts with new keys.** iOS keeps the app's Keychain items when you delete the app, but not its files. When the app finds no database at all, as after a reinstall, it makes every key new, the Secure Enclave key and Factor A included, before it creates one, so the new database never gets the key of the one that was deleted. An app that is updated keeps its database and the keys that open it. If the app cannot tell whether the database is there, it changes nothing and the unlock fails.
- **Data is tied to the device, with no recovery.** If the device is lost, or its Secure Enclave key is gone, as when the same iPhone is erased and restored, the data cannot be decrypted anywhere. Only a transfer made beforehand keeps the cards.
- **A lock does not stop a photo being read.** Reading the text on a card's photos continues for a few seconds after a lock, so those photos can stay in memory that long. The same goes, for a moment, for a passport page whose small preview is being made in Edit or Export, or that is being prepared to show on an opened passport or in Present, and for the one page of a PDF from Files whose small preview is being made as you choose a page.
- **Editing a card overwrites, but does not erase.** Changing a card's details or replacing or removing its photos writes the new data over the old, and nothing is saved until you tap Save. Save waits while a card number you typed cannot be read, so a value is never saved empty without you seeing it. A date is saved exactly as you typed it or as it was read. A country can be anything: one the app recognizes is saved as that country, anything else exactly as you entered it. The old details and photos can remain in unused parts of the encrypted database file, the same as after deleting a card. They stay encrypted, and the app never offers them back. Card names saved by earlier versions, which the app now makes from a card's details each time it shows them, can remain there the same way. A transfer doesn't carry any of these leftovers.
- **The lines along the bottom of a passport's photo page aren't stored.** The app reads the two lines of letters, digits and `<` signs to fill in the passport's details, and keeps only the details. Earlier versions stored the lines, encrypted, with the passport; they repeat its number, names, dates and personal number. A passport saved by one of those versions keeps its lines, unused and shown nowhere, until you edit it and save. A passport's other pages (a spread, a cover, visas) are stored as photos beside it, encrypted the same way. A page you add from an opened passport's + is stored when you tap Save on its Review screen.
- **The camera reads a passport's photo page as it looks at it.** While you point the camera at a passport, it reads the text in the video on your device to find the two lines. Nothing it reads is kept, apart from two lines that pass every check and take the photo automatically: they go in memory with that photo to the details screen to fill in the passport's details. A photo you take with the shutter carries no lines. The lines themselves are never stored. If the app locks while the camera is reading a frame, that frame stays in memory until the read ends, a moment later.
- **The photo and file pickers and the share sheet close a moment later.** They are run by iOS, which finishes closing them a little after a lock: about a second later in tests. Until then, the screen that opened one can stay in the app's memory. A photo you picked is let go even if iOS never reports that its picker has closed, and a photo or file a picker hands over after the app has locked opens nothing. For a picker opened from an opened passport's +, that screen is the wallet itself, with your cards; in tests it was let go at once. Files you were sharing are deleted at the lock itself.
- **A menu or a "copied" message can show for half a second after a lock.** If one is up when the app locks while your cards slide back, it can show through the lock screen until the cards are put away. It shows names only, such as "Card number copied", never the detail itself.
- **After locking itself in the background, the app waits for your cards to leave its memory.** iOS pauses an app in the background as soon as it stops asking for time, so after it locks itself the app keeps running until the layer holding your cards has been let go of, for at most 5 seconds. How long that takes has not been measured on an iPhone. If it takes longer, the cards it had loaded, and a card you were in the middle of adding or editing, can stay in its memory until you open it again. The same goes when the app locks because iOS's time for it ran out, which happens with Auto-lock set longer than that time: there it does not wait at all, since iOS expects it to stop. The encrypted database itself is locked. If you come back during the wait, unlock, and leave again or lock your iPhone, the app locks again as usual.
- **A card you were sharing when the app ended stays until you open it again.** If the app ends without locking while you share a card (it crashes, you swipe it away in the app switcher, iOS closes it, or the phone turns off), the exported photos stay in the app's temporary folder until you next open the app, which deletes them. Until then they can be read while your phone is unlocked.
- **Files you import stay where they are.** The app makes no copy of a file you choose in Files, and the original stays where you stored it. A PDF being added is held in memory while its pages are needed.
- **The Simulator is not secure.** Without a Secure Enclave (as in the Simulator), Factor A is stored in the Keychain unencrypted and no authentication prompt is shown.
- **Not verified on an iPhone yet:** whether iOS keeps the database out of an iCloud restore and of Quick Start as asked, and how a Secure Enclave key behaves after the same iPhone is erased and restored. If a case is told apart wrongly, Try again on the "Cards can't be opened" screen costs nothing.
