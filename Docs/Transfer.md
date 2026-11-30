# Transfer Between iPhones

How the wallet moves from one iPhone to another. The security side, and how it fits the rest of the encryption, is in [Security.md](Security.md#transfer-between-iphones).

The whole user database goes over as one file. The receiving iPhone shows a code; the sending iPhone scans it, seals a copy of its wallet to the key in the code, and hands the file to the share sheet. AirDrop is the expected way, but any channel works: the file opens only on the iPhone that showed the code, while its transfer screen is up. No server of the app's is involved.

The code (`Model/Transfer`) never sees the wallet's keys. It touches the wallet through two functions: `UserDatabase.exportCopy` on the sending iPhone and `UserDatabase.replaceWallet` on the receiving one (`UserDatabase+Transfer.swift`), with `UserDatabase.checkCopy` between them.

## Flow

| Receiving iPhone | Sending iPhone |
|---|---|
| Transfer from another iPhone: onboarding, the empty wallet when its archive is empty too (with archived cards it offers Open Archive instead), the recovery screen, Settings › Transfer Cards › Receive from Another iPhone, or the alert after an import that didn't finish. Shows the code and "Waiting for your cards…", with a warning above it when the cards there would be replaced, and under it "If the file opens in Files, tap Share, then Cardholder." | |
| | Settings › Transfer Cards › Send to Another iPhone: a guide, then Scan Code opens the camera. |
| | The code is read: "Send your cards to the iPhone you just scanned?" with the card count. |
| | Send: authentication (`LAContext`, `.deviceOwnerAuthentication`), then "Preparing", then the share sheet. |
| | The share sheet reports the file handed on: "Cards sent". Closed without sending: back to the question. |
| The file opens in the app: Import or Replace, asked first. A file that comes by AirDrop goes to Files first (Downloads), which iOS 17 and later open instead of the app, by design; Share › Cardholder opens it in the app. | |
| "Importing", then "12 cards transferred". Done opens the wallet. | |

The sending iPhone keeps its cards and can't tell whether the other iPhone imported them.

## The code

The code is a QR code of text, which every QR reader hands back intact:

```
PRIVACYCARDHOLDER:<base64url, no padding>
```

The bytes after the prefix are the request:

| Bytes | Field |
|---|---|
| 1 | Format version, 1 |
| 16 | Session ID, random |
| 33 | P-256 key-agreement public key, compressed |

The receiving iPhone makes the key pair and the session ID for each transfer screen (`TransferSession`) and keeps the private key in memory only. The request's hash, SHA-256 over its bytes, binds a file to the code it answers. Text with another prefix or format version, or a key that doesn't decode, is not a code (`TransferRequest(text:)`); the camera passes over it.

## The file

`Privacy Cardholder Transfer.cardholdertransfer`, of the type `com.olegdreyman.IDWallet.transfer` (conforming to `public.data`), which the app declares and opens as its owner. Three parts, one after another (`TransferPackage`):

**1. Header**, in the clear. Integers are big-endian.

| Bytes | Field |
|---|---|
| 8 | `PCTRANSF` |
| 1 | Format version, 1 |
| 16 | Session ID, from the code |
| 32 | The request's hash |
| 2 | Length of the encapsulated key |
| 65 | HPKE encapsulated key |
| 4 | Length of the sealed manifest |
| 8 | Length of the copy |

**2. Manifest**, JSON, sealed with HPKE (`P256_SHA256_AES_GCM_256`: DHKEM P-256, HKDF-SHA256, AES-256-GCM, base mode) to the code's public key, with `info` = `IDWallet.Transfer.v1` followed by the request's hash, and the whole header as associated data:

| Field | |
|---|---|
| `transferKey` | 32 random bytes, the copy's SQLCipher key |
| `databaseSHA256` | SHA-256 of the copy |
| `databaseByteCount` | The copy's length |
| `latestMigration` | The last of the sending app's migrations that the wallet has applied |
| `cardCount` | Every card in the wallet, archived ones too. The receiving iPhone counts the copy's cards instead. |

**3. Copy** of the user database, made by `sqlcipher_export` into a new file under the transfer key (SQLCipher raw key, rollback journal, one file).

Each part is bound to the one before it: the header into the seal as associated data, the copy into the manifest by its hash and length, and the manifest to the code by `info`. A changed byte anywhere, a file cut short or with more after it, fails.

## Receiving

The system copies the opened file into `Documents/Inbox`; the app reads it and deletes it (`TransferReceiving.receive`). Off the main actor, in order, each failure ending with an alert and the code still up:

1. `PCTRANSF` and format version 1; otherwise not a transfer, or a newer format ("Update Privacy Cardholder on this iPhone").
2. The session ID and the request's hash are the code on screen's; otherwise "This transfer has ended". So is any file that arrives with no transfer screen up.
3. The lengths are within bounds and the manifest unseals; otherwise "Couldn't read the transfer".
4. The copy is written out while its SHA-256 is computed; its length and hash must match the manifest's, or the copy is deleted.
5. A `latestMigration` this app doesn't know asks to update this iPhone.
6. `UserDatabase.checkCopy` opens the copy read-only with the transfer key, `trusted_schema` off and `cell_size_check` on (not in defensive mode, which only the variadic `sqlite3_db_config` sets and Swift can't call; it guards against writes, which a read-only connection can't make): `PRAGMA quick_check` must pass; a migration this app doesn't know asks to update; the applied migrations must be this app's, in order, with none missing; and the schema must equal what this app's migrations make at the copy's last one, compared structurally (`DatabaseSchemaDescription`), every object and none left out by name: SQLite loads an object of any name from a file, its own `sqlite_` prefix included. It returns the copy's latest migration and card count.

While the code is up, a warning above "Waiting for your cards…" says what an import would replace, read once as the screen opens (`TransferReceiving.replacedCards()`): "Receiving replaces the 12 cards on this iPhone, including 2 in the Archive." over an unlocked wallet with cards (without the archive part when none are archived, "the 2 cards in the Archive" when all are); "Receiving replaces all cards on this iPhone." over a locked one, which can't be counted; "Receiving replaces the cards that can't be opened." from the recovery screen. Over no wallet, or one with no cards in the wallet or the archive, there is no warning.

Then the screen asks, with the checked copy's card count: "Import 12 cards?" over no wallet or an empty one; "Replace 3 cards with 12 from the other iPhone?" over an unlocked wallet with cards; "Replace the cards on this iPhone with 12…" over a locked one, or, from the recovery screen, with "The cards that can't be opened will be deleted."

`UserDatabase.replaceWallet` then:

1. Moves the copy into `IDWalletDB/transfer-staging/`. Nothing of the wallet has been touched; a full disk ends here ("Not enough space on this iPhone").
2. Detaches `user_db` and deletes its files.
3. Replaces every key (`DatabaseEncryption.replaceAllKeys`) and unlocks the session with the new Factor A.
4. Re-keys the copy from the transfer key to the wallet's key (`sqlite3_rekey`), on a writable connection with `trusted_schema` off. It is the copy's only writable connection, and only a checked copy gets there: the import takes a `ReceivedCopy`, which only `TransferReceiving.open` makes, after `checkCopy`.
5. Moves it to `IDWalletDB/user/user_db.sqlite`, deletes the staging folder, and marks `IDWalletDB/` excluded from backup again.

Done opens the wallet with the unlock the lock screen runs, which needs no prompt with the session unlocked; the copy's remaining migrations run as it attaches. Over onboarding the success page stays up until the wallet is open under it and then slides away, with neither onboarding nor the lock screen in between ([Security.md](Security.md#first-launch)); elsewhere the screen closes and the lock screen's unlock opens the wallet. A failure between 2 and 5 locks the session, deletes the staging folder and shows "Couldn't import the cards". A staging folder found at launch means the app ended in between: launch deletes it, and the lock screen shows "Transfer didn't finish".

## Sending

`TransferSending` runs inside the unlocked window, so a lock ends it. After authentication it writes, off the main actor, into `tmp/Transfer/Sending/<UUID>/` (`TransferFiles`):

1. The copy (`UserDatabase.exportCopy`): `ATTACH` a new file under a random transfer key, `sqlcipher_export` the attached `user_db` into it, `DETACH`. It reports the wallet's latest applied migration and card count.
2. The sealed file (`TransferPackage.write`), with `.completeUnlessOpen` protection. The copy is deleted.

A full disk at either step shows "Not enough space on this iPhone". The share sheet gets the sealed file. Its folder is deleted when the send screen closes, on lock and at launch.

## Simulator

The simulator has no camera. In DEBUG simulator builds the receiving screen's code has a Copy Code menu (long press) and the sending camera a Paste button. To transfer between two simulators: copy the code on one, `xcrun simctl pbpaste <receiver> | xcrun simctl pbcopy <sender>`, Paste on the other, Send, then take the sealed file from the sender's `tmp/Transfer/Sending/` while the share sheet is up and open it on the receiver with `xcrun simctl openurl <receiver> file:///…/Privacy%20Cardholder%20Transfer.cardholdertransfer`. Sending authenticates with `.deviceOwnerAuthentication`, which on the simulator asks for a passcode unless Face ID is enrolled; with it enrolled, `xcrun simctl spawn <udid> notifyutil -p com.apple.BiometricKit_Sim.pearl.match` passes it.

## Versions

Both the code and the file carry format version 1, and the HPKE `info` names `v1`. A receiving iPhone refuses a newer file format or a newer wallet and asks to update itself; the sending iPhone doesn't check the receiver's version. A code of a newer format is not read as a code.
