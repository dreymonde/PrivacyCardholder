# Database Encryption Architecture

## Overview

IDWallet protects user data using SQLCipher-encrypted SQLite with a two-factor key derivation model. A persistent GRDB `DatabasePool` hosts a plaintext master database and attaches/detaches an encrypted user database across lock and unlock transitions.

The final SQLCipher key is never stored. It is derived on demand from two independent secrets each time a connection attaches the encrypted database.

### Goals

1. Secure Enclave involvement in gating access to the database key.
2. A stable GRDB `DatabasePool` that stays alive across lock and unlock transitions.
3. An encrypted `user_db` SQLCipher database, attached to the plaintext host database while unlocked and detached while locked.
4. One user authentication prompt per unlocked app session.
5. No long-lived storage of the final SQLCipher key.
6. Clear lock/unlock boundaries.

While unlocked, the app must hold enough authority to attach and key SQLCipher connections. The design minimizes the lifetime and exposure of the final SQLCipher key within that constraint.

### Threat Model

In scope: an attacker who gets an offline copy of the device's data without the user unlocking IDWallet for them. That covers a copy of a locked device, including one kept to attack later with future exploits, and a copy of an unlocked device handed over without IDWallet being opened.

Out of scope: a user who gives up the device passcode, or who opens and unlocks IDWallet on demand. Both hand over the authentication the design relies on.

---

## Databases

| Database | File | Encryption |
|---|---|---|
| Master | `Application Support/IDWalletDB/master/master_db.sqlite` | None (host pool) |
| User | `Application Support/IDWalletDB/user/user_db.sqlite` | SQLCipher with HKDF-derived key |

Both databases are opened as GRDB `DatabasePool`s, which run in WAL mode, so each has `-wal` and `-shm` files beside it.

The app sets no default Data Protection class (it has no entitlements file), so its files use iOS's default, `completeUntilFirstUserAuthentication`. The exception is exported files, written with complete protection ([Exporting a Card](#exporting-a-card)). `user_db` does not rely on it; it is encrypted by SQLCipher regardless.

The master `DatabasePool` remains open for the entire app lifetime. The user database is attached to it as the `user_db` schema while unlocked and detached while locked. The app launches locked; the user database is attached only after the user unlocks. None of the launch setup in `IDWalletApp.init` (deleting leftover exports and transfer files, deleting the staging folder of an import that didn't finish ([Transfer Between iPhones](#transfer-between-iphones)), marking `IDWalletDB/` excluded from backup ([Backups](#backups)), opening the master database, creating `UserDatabaseAutoLock` and `AppSwitcherPrivacyCover`) runs unless `@Dependency(\.context)` is `.live`, which a normal launch is; a test host or a preview is not, and opens no database and shows no `ContentView`.

---

## Key Material

### Factor A — Secure Enclave-Gated Session Secret

- A random 32-byte value, made only together with a new user database, with the other keys ([Keys and a New Database](#keys-and-a-new-database)).
- Never stored in plaintext. The plaintext is held in a `FactorA` object in RAM during an unlocked session (see [Security Properties](#security-properties) for transient copies).
- Encrypted at rest using ECIES (`eciesEncryptionCofactorVariableIVX963SHA256AESGCM`) with a Secure Enclave P-256 public key.
- The encrypted blob is stored in Keychain under `user_db.encryptedFactorA`.
- Decryption requires the Secure Enclave private key, which is gated by `userPresence` (Face ID / Touch ID / passcode).
- The decrypted 32 bytes are used as Factor A directly; there is no further derivation step.
- The `FactorA` class zeroes its `data` buffer on `resetBytes()` and in `deinit`. The buffer is one the app allocates: the bytes `SecKeyCreateDecryptedData` returns, or a Keychain read in degraded mode, are copied into it (`Data(copyingBytesOf:)`) rather than bridged, because zeroing a `Data` bridged from a `CFData` moves it to a new buffer and leaves the one that held the bytes as it was. So the zeroing reaches the copy the session held. The framework's own buffer is released without zeroing ([Known Gaps](#known-gaps)). A decrypted Factor A of the wrong length is zeroed the same way before `invalidDecryptedFactorALength` is thrown (`DatabaseEncryption.requireByteCount`).
- A new Factor A is zeroed once it is encrypted. `SecureEnclave.encryptFactorA` passes it to `SecKeyCreateEncryptedData` bridged to `CFData`, which shares the `Data`'s bytes rather than copying them, and nothing holds them after the call, so the zeroing reaches the only copy the app made. Checked on the iOS 26.5 simulator with a software P-256 key: the Secure Enclave's public key, which the encryption uses, is not in the Secure Enclave, but that path does not run on the simulator.

**Secure Enclave key attributes:**

```
Tag:            com.olegdreyman.IDWallet.database-encryption.v1.user_db.secureEnclaveKey
Type:           kSecAttrKeyTypeECSECPrimeRandom, 256-bit
Token:          kSecAttrTokenIDSecureEnclave
Access control: [.privateKeyUsage, .userPresence]
Accessibility:  kSecAttrAccessibleWhenUnlockedThisDeviceOnly
```

The private key is non-exportable. It is found by its application tag: the one above, or, after an old key that couldn't be deleted, that tag followed by `.` and a random UUID, kept in the Keychain item `user_db.secureEnclaveKeyTag` ([Keys and a New Database](#keys-and-a-new-database)). It is made only with the other keys; a lookup that finds no key makes none.

**Degraded fallback:** When `DatabaseEncryption.SecureEnclave.isAvailable` is `false`, Factor A is stored and loaded as a plaintext Keychain item under `user_db.degradedFactorA` with no user-presence requirement. `isAvailable` is always `false` on the simulator and mirrors `CryptoKit.SecureEnclave.isAvailable` on device. The fallback is compiled into release builds.

### Factor B — Silent Device-Local Keychain Secret

- A random 32-byte value.
- Stored in Keychain under `user_db.factorB`.
- Accessibility: `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`.
- No `userPresence` requirement — fetched silently during key derivation.
- Made only together with a new user database, with the other keys ([Keys and a New Database](#keys-and-a-new-database)). Reading a Factor B that isn't there throws `keysUnavailable` and makes none.
- `FactorB.resetBytes()` zeroes the app's copy after each key derivation, in place: a Keychain read is copied into a buffer the app allocates (`Keychain.existingData`). The buffer the Keychain read returned is not zeroed ([Known Gaps](#known-gaps)).
- A stored value of the wrong length, Factor B, the database ID or the degraded Factor A, is zeroed in place before `invalidStoredKey` is thrown.
- A new value is passed to `SecItemAdd` bridged to `NSData`, which shares the `Data`'s bytes rather than copying them, and nothing holds them after the call (checked on the iOS 26.5 simulator), so the app's zeroing of a value it does not keep, such as one another thread stored first, reaches the only copy it made.

### Database ID — HKDF Salt

- A random 32-byte value.
- Stored in Keychain under `user_db.databaseID`.
- Not secret.
- Used as the HKDF salt.
- Made only together with a new user database, with the other keys ([Keys and a New Database](#keys-and-a-new-database)). Reading a database ID that isn't there throws `keysUnavailable` and makes none.

### Purpose Info — HKDF Info

The fixed string `IDWallet.DatabaseEncryption.SQLCipher.v1.<schemaName>`, used as HKDF info so the same factors cannot produce the same key for an unrelated purpose.

All Keychain items use service `com.olegdreyman.IDWallet.database-encryption.v1`.

---

## SQLCipher Key Derivation

The SQLCipher key is derived per attachment using HKDF-SHA256:

```swift
HKDF<SHA256>.deriveKey(
    inputKeyMaterial: SymmetricKey(data: factorA.data + factorB.data),
    salt: databaseID.data,
    info: Data("IDWallet.DatabaseEncryption.SQLCipher.v1.user_db".utf8),
    outputByteCount: 32
)
```

The 32-byte output is formatted as a SQLCipher raw-key literal `x'<64 hex characters>'`. SQLCipher interprets this as the exact 256-bit key and bypasses its passphrase KDF. The literal is built byte by byte, directly from the `SymmetricKey`'s bytes, into a heap-allocated `UnsafeMutablePointer<CChar>` buffer, which is wiped with `memset_s` before deallocation. The app code does not copy the derived key into any other buffer and does not build the literal as a Swift `String`; see [Intentional Debug Behavior](#intentional-debug-behavior) for the DEBUG trace exception.

The intermediate `inputKeyMaterial` buffer is wiped after use. The derived key itself lives only in the CryptoKit `SymmetricKey`.

Factor A's bytes are copied into `inputKeyMaterial` first, while the session's lock is held (`DatabaseEncryption.withFactorABytes`): `beginLock` zeroes Factor A under the same lock, so it never runs while the bytes are read. A session that is not unlocked throws there, before Factor B and the database ID are read from the Keychain, so a locked session does not read them. Key derivation never makes a key.

---

## Session State Machine

`DatabaseEncryption` maintains a per-schema session state, protected by `NSLock`:

```
.locked   ──unlock()──►  .unlocked(factorA:)
.locked   ◄──completeLock()──  .locking
.unlocked(factorA:)  ──beginLock()──►  .locking
.unlocked(factorA:)  ──completeLock()──►  .locked
```

The last transition happens when a lock starts while an unlock's prompt is up. `beginLock` finds `.locked` and changes nothing, the unlock then sets `.unlocked`, and the lock's barrier, running after that, detaches whatever the unlock attached and sets `.locked`.

- **`.locked`**: Default state. Key derivation is blocked. `canAttachDatabase` returns `false`.
- **`.unlocked(factorA:)`**: Factor A held in RAM. Key derivation is allowed.
- **`.locking`**: Transition in progress. Factor A has been zeroed. Key derivation is blocked. `canAttachDatabase` returns `false`. The session moves to `.locked` only once the write connection has `user_db` detached, so a `DETACH` that throws leaves it here (see [Lock Flow](#lock-flow)).

`unlock()` returns without prompting when the state is already `.unlocked`, and throws when it is `.locking`. The prompt can stay up for as long as the user takes, so after it `unlock()` checks the state again, under the lock (`finishUnlock(with:forSchema:)`): only a session still `.locked` takes the new Factor A. If another unlock finished meanwhile, the new Factor A is zeroed and discarded, and the session keeps the first one; if a lock has begun since, the new Factor A is zeroed and discarded the same way, the session stays `.locking`, and `unlock()` throws `.locking`, as it does before the prompt.

`beginLock()` immediately zeroes Factor A bytes, under the lock and so never while a key derivation copies them, and transitions to `.locking`, so the key cannot be derived again even before the `DETACH` SQL executes. From `.locking` or `.locked` it changes nothing.

---

## Unlock Flow

Triggered by `MasterDatabase.attachUserDatabase(database:)` from the lock screen (`LockScreen`), and on a first launch from the setup page instead ([First Launch](#first-launch)). On the lock screen, both the turn-lock control and the unlock button start it as soon as they are tapped, together with the turn-lock animation. Both controls are disabled while an unlock is in progress. `attachUserDatabase` is `@concurrent`, so the whole flow below runs on the global concurrent executor rather than on the caller's actor: `SecKeyCreateDecryptedData` blocks its thread for as long as the authentication prompt is on screen, and on the main thread that would freeze the UI, including the lock screen's animations. The unlock button names the method the prompt will use: Face ID, Touch ID or Optic ID when `LAContext` can evaluate biometrics, otherwise the passcode, which `.userPresence` falls back to.

1. `DatabaseEncryption.unlock(forSchema: "user_db")`
   - Prepares the keys (`prepareKeys(forSchema:)`): with no file of the user database, makes new ones; with one, checks that every key is there and throws `keysUnavailable` if one isn't, before any prompt ([Keys and a New Database](#keys-and-a-new-database)).
   - Loads the Secure Enclave private key reference by its tag, and the encrypted Factor A blob from Keychain. Either one missing throws `keysUnavailable`.
   - Calls `SecKeyCreateDecryptedData` — this triggers Face ID / Touch ID / passcode.
   - Validates the decrypted length is 32 bytes.
   - Allocates a `FactorA` object with the plaintext bytes.
   - Sets session state to `.unlocked(factorA:)`, if it is still `.locked` ([Session State Machine](#session-state-machine)).
   - When the state is `.locking` (a lock is running, or a previous lock's `DETACH` threw), `unlock` throws `.locking`, and `attachUserDatabase` runs the [Lock Flow](#lock-flow) and then calls `unlock` again. Its barrier runs after the running lock's barrier, if there is one, and retries a `DETACH` that threw. A `DETACH` that throws again is rethrown, and the session stays `.locking`.
2. If the user database already has an attach path (it is attached, or an attach is in progress), the call returns here.
3. `UserDatabase.preparedUserDatabasePath(schemaName:)` — opens a temporary standalone pool on the user database:
   - Calls `sqlite3_key` with the raw-key literal on each connection.
   - A wrong key fails as the pool opens its first connection, before migrations: GRDB reads `sqlite_master` to check the file (`Database.validateFormat`, GRDB 7.10.0), SQLCipher answers `SQLITE_NOTADB`, and the open throws `DatabaseEncryption.Error.wrongKey`, through the same mapping as the `ATTACH` ([Raw ATTACH SQL](#raw-attach-sql)). At unlock this is where a wrong key shows first.
   - Runs database migrations.
   - Closes the pool, returning the file path.
4. The attach path for `user_db` is set so newly created read connections attach the user database.
5. `database.barrierWriteWithoutTransaction` on the master pool:
   - Derives key, formats raw-key literal.
   - Executes `ATTACH DATABASE ? AS "user_db" KEY ?` with bound parameters. A key that does not decrypt the file fails the `ATTACH` itself with `DatabaseEncryption.Error.wrongKey` ([Raw ATTACH SQL](#raw-attach-sql)).
   - Sets up custom functions, temporary views, and triggers.
   - Calls `database.invalidateReadOnlyConnections()`.
   - Updates `databaseConnectionStates` to `isAttached = true`.
6. If step 3, 4 or 5 throws, the full [Lock Flow](#lock-flow) runs before the error is rethrown. A failed unlock therefore never leaves Factor A in RAM.

A cancelled authentication prompt fails step 1. `SecKeyCreateDecryptedData` returns the prompt's error, which the Security framework hands on unchanged from LocalAuthentication or CryptoTokenKit. `SecureEnclave.factorADecryptionError` turns `LAErrorDomain` codes `userCancel` (-2, the user cancelled), `systemCancel` (-4, the system cancelled, for example when the app left the foreground) and `appCancel` (-9), `TKErrorDomain` code `canceledByUser` (-4), and `NSOSStatusErrorDomain` code `errSecUserCanceled` (-128), into `DatabaseEncryption.Error.authenticationCancelled`; every other `LAErrorDomain` code (a failed authentication, the fallback button, not interactive, biometry locked out or not available, no passcode set and the rest) into `authenticationFailed`; and every other error into `factorADecryptionFailed`. The session stays `.locked` and nothing is attached. The lock screen catches `authenticationCancelled` and returns to idle: the knob turns back and the controls are enabled, with no error haptic, no shake and no reported issue. Every other unlock error gives the error haptic and the shake. The simulator has no Secure Enclave, so which of these codes a device returns is not verified in this project.

The lock screen sorts the other errors (`LockScreen.attachUserDatabase`). One that means the keys on this iPhone can't open the database (`DatabaseEncryption.Error.meansKeysUnusable`: `keysUnavailable`, a Keychain error, a Secure Enclave key lookup that failed, a stored key of the wrong length, a Factor A that doesn't decrypt or decrypts to the wrong length, and `wrongKey`) is logged and shows the [Recovery Screen](#recovery-screen). `authenticationFailed` is not one of them: authentication that didn't pass says nothing about the keys. Any other is reported as an issue and reads "Couldn't unlock. Try again."; it never offers to delete anything. Which error a dead Secure Enclave key gives, and whether before or after the prompt, is undocumented and not verified on a device ([Known Gaps](#known-gaps)).

After step 5, existing read connections are invalidated. New read connections attach the user database during `prepareDatabase` (see below).

`ATTACH` verifies the key, so no separate query runs against `user_db` after it ([Raw ATTACH SQL](#raw-attach-sql)).

---

## Lock Flow

Triggered by `MasterDatabase.detachUserDatabase(database:)`, from the manual "Lock" action in the wallet card stack, from [Automatic Lock](#automatic-lock), and from a failed unlock.

1. `DatabaseEncryption.beginLock(forSchema: "user_db")`
   - Zeroes Factor A bytes immediately.
   - Sets state to `.locking`.
2. The attach path for `user_db` is cleared so new connections will not attempt attachment.
3. `database.invalidateReadOnlyConnections()` drops the read connections: idle ones at once, and one in use once its read ends, when the pool closes it. This is done here as well as in the barrier: GRDB 7.10.0 checks for cancellation before it runs the barrier's closure (`DatabasePool.barrierWriteWithoutTransaction`), so a lock from a task that is already cancelled throws `CancellationError` with the closure skipped, and without this the read connections would keep `user_db` attached. The session stays `.locking` and the write connection keeps `user_db` attached until the next lock or unlock, as with a `DETACH` that throws (step 5).
4. `database.barrierWriteWithoutTransaction` on the master pool:
   - Calls `database.invalidateReadOnlyConnections()` first, so read connections are dropped even if a later step throws.
   - Checks `PRAGMA database_list` to confirm `user_db` is attached.
   - Resets every prepared statement on the write connection (`Persistence.SQLite.resetAllStatements`, through `sqlite3_next_stmt`, as GRDB's internal `resetAllPreparedStatements` does). A statement stepped but not reset keeps a read of `user_db` open, which would make the `DETACH` fail.
   - Executes `DETACH DATABASE "user_db"`.
   - Calls `DatabaseEncryption.completeLock(forSchema: "user_db")`, which sets state to `.locked`.
   - Updates `databaseConnectionStates` to `isAttached = false`, whether or not the steps above threw (step 5).
5. If the `PRAGMA` check or the `DETACH` throws, the error is rethrown and the session stays `.locking`: Factor A was zeroed in step 1 and read connections were dropped in steps 3 and 4, but the write connection can still have `user_db` attached, and with it the key material SQLCipher holds for it. Key derivation stays blocked, and the next lock, or the next unlock ([Unlock Flow](#unlock-flow), step 1), runs the barrier again. `databaseConnectionStates` is set to detached all the same, before the error is rethrown: the wallet's screens follow it, and a `.locking` session can read nothing, so every lock takes the wallet down and shows the lock screen, from the Lock button as from the [automatic lock](#automatic-lock) ([Lock Screen and Wallet Presentation](#lock-screen-and-wallet-presentation)). No way to make the `DETACH` fail is known in the app. SQLite refuses it while a statement that read `user_db` on the same connection has not been reset, which the barrier does first; inside a transaction that read it, which cannot be open (GRDB ends any database access that leaves one open with a fatal error, and the barrier begins none); and while a backup reads the database, which SQLCipher does not start for an encrypted database. If only the `databaseConnectionStates` update throws, `user_db` is already detached and the session is `.locked`, but the wallet stays on screen, showing the cards it already loaded. See [Known Gaps](#known-gaps).

Factor A is wiped before `DETACH`, not after. Wiping first guarantees no new key derivation can start once a lock begins; already-attached connections keep working until the barrier detaches and invalidates them.

---

## Keys and a New Database

Keys are made only together with a new user database, so a database never meets keys that weren't made for it, and an unlock never makes a key while a database is there. `DatabaseEncryption.prepareKeys(forSchema:)` runs first in every unlock, under a lock of its own:

- **No database.** When the live app finds no file of the user database at all, neither `user_db.sqlite` nor its `-wal`, `-shm` or `-journal`, it replaces every key: it deletes the encrypted and the degraded Factor A, Factor B and the database ID, makes a new random Factor A, a new Secure Enclave key and encrypts Factor A to it (or, without a Secure Enclave, stores the degraded Factor A), and makes a new Factor B and database ID. The unlock then creates the database under them. This covers a first launch, a reinstall (iOS keeps an app's Keychain items when the app is deleted, but not its files, so a database made under the old keys would get the key of the one that was deleted) and a restore that left the database out ([Backups](#backups)). Keys replaced this way stay this launch's until a database is made with them, so an unlock cancelled at its prompt, or two unlocks at once, don't replace them again. A file counts as missing only when `lstat` reports `ENOENT` for it; any other error throws, the unlock fails and nothing is replaced, since replacing the keys of a database that exists would lose its cards for good.
- **A database.** Every key must be there: the encrypted Factor A and the Secure Enclave key (or the degraded Factor A), Factor B and the database ID. One that is missing throws `keysUnavailable` before any prompt, and nothing is made. This is a database restored from a backup made before the exclusion, or brought over in some other way, whose `ThisDeviceOnly` keys stayed behind; it goes to the [Recovery Screen](#recovery-screen).
- Tests and previews open a temporary file of their own whatever the path, so outside the live app the production path says nothing: keys are made when any is missing.

A new Secure Enclave key replaces the old one, which is deleted first. A key that can't be deleted keeps its tag, as a restored key on an erased iPhone may (one report had the deletion fail with `-4`); the new key then gets the default tag followed by `.` and a random UUID, recorded in the Keychain item `user_db.secureEnclaveKeyTag` (`kSecAttrAccessibleWhenUnlockedThisDeviceOnly`, like the other items), and every lookup uses that tag. A replacement that deletes an old key under the default tag goes back to the default tag and deletes the item.

Keys are also made by a transfer's import ([Transfer Between iPhones](#transfer-between-iphones)) and deleted by Start a new wallet ([Recovery Screen](#recovery-screen)). Where the Secure Enclave keys live is a dependency (`FactorAKeyStore`): the Secure Enclave in the app, nowhere in tests, and an ordinary Keychain key in the tests of the Secure Enclave path.

## First Launch

`ContentView` shows onboarding while no file of the user database exists: on a first launch, after a reinstall, after a restore that left the database out, and after Start a new wallet. Its Get started pushes the setup page (`WalletSetupView`), which says what will release the wallet's key, as read from `LAContext` (`WalletSetupProtection.current()`): Face ID, Touch ID or Optic ID when biometrics can be evaluated, otherwise the passcode. With Face ID or Optic ID it asks the user to allow the app to use it, since iOS asks for that permission at the first prompt (`NSFaceIDUsageDescription`). With no passcode set (`canEvaluatePolicy(.deviceOwnerAuthentication)` fails with `passcodeNotSet`) the page asks for one and offers only Open Settings: without a passcode there is neither biometrics nor a passcode for `.userPresence` to ask for. It names the Settings item the iPhone has, from `LAContext.biometryType`, which `canEvaluatePolicy` sets whatever it returns: Face ID & Passcode, Touch ID & Passcode, Optic ID & Passcode, or Passcode. The protection is read again whenever the app becomes active, so the page follows a passcode set in Settings. Open Settings opens the Settings app through the undocumented `App-prefs:` URL, and the app's own page in Settings (`openSettingsURLString`) if that doesn't open. The page also opens the Security Overview in a sheet.

Create Wallet runs the [Unlock Flow](#unlock-flow) (`ContentView.createWallet`), which makes the keys and the empty database ([Keys and a New Database](#keys-and-a-new-database)) and asks for authentication once. The lock screen isn't shown: it lies dismissed under the wallet, drawn at zero opacity, until the next lock, and onboarding fades out over the wallet as it appears. A cancelled prompt returns to the page with nothing shown. Any other error is reported as an issue and reads "Couldn't create the wallet. Try again."; the keys stay this launch's, so trying again doesn't replace them. Onboarding's Transfer from another iPhone makes the wallet by the transfer's import instead, which leaves the session unlocked. Its Done runs the same unlock with no prompt (`ContentView.openImportedWallet`) while the transfer screen's success page stays up; onboarding goes under it without showing, and the success page slides away once the wallet is open, without the lock screen. Should that unlock fail, the lock screen takes over from onboarding, whose unlock says why, and the transfer screen closes. A transfer started anywhere else opens the wallet through the lock screen's unlock.

---

## Recovery Screen

When an unlock fails with an error that means the keys can't open the database ([Unlock Flow](#unlock-flow)), the lock screen reads "Cards can't be opened" and "These cards were added on a different iPhone.", mutes the placeholder stack, disables the turn-lock control and offers, in place of the unlock button, Transfer from another iPhone ([Transfer Between iPhones](#transfer-between-iphones)), Try again and Start a new wallet. Try again runs the unlock again, so a wrong diagnosis costs nothing. The screen deletes nothing by itself.

Start a new wallet asks first ("Start a new wallet?", "The cards on this iPhone will be deleted.", "Delete and start over" or Cancel) and only then deletes the wallet (`UserDatabase.deleteWallet`): it detaches `user_db`, deletes `user_db.sqlite` with its `-wal`, `-shm` and `-journal`, and deletes every key of the schema (`DatabaseEncryption.deleteAllKeys`): the encrypted and the degraded Factor A, Factor B, the database ID, the Secure Enclave key and its tag item. A Secure Enclave key that can't be deleted stays under its tag, and the next key gets a tag of its own. The master database stays. With no database left, the app shows onboarding, as on a first launch, and Create Wallet on its setup page makes a new, empty wallet under new keys ([First Launch](#first-launch)). No exported file is left by then: the wallet is locked.

---

## Backups

`Application Support/IDWalletDB/`, the folder of both databases, is marked excluded from backup (`isExcludedFromBackup`) at every launch and after a transfer's import, and the mark is read back; one that doesn't read back is reported (`Persistence.excludeDatabasesFromBackup()`). Apple documents the exclusion as a request that some file operations can undo, which is why it is set again each time. A backup therefore holds no database, and an iPhone restored from it, or set up by Quick Start, starts like a fresh install: no database, new keys, onboarding. Cards move between iPhones only through a transfer.

A restore of a backup made before the exclusion, or one where the exclusion didn't hold, brings back a database without its `ThisDeviceOnly` keys: the unlock finds a key missing, or keys that don't open it, and shows the [Recovery Screen](#recovery-screen). Whether the exclusion holds through an iCloud restore and through Quick Start is not verified on a device ([Known Gaps](#known-gaps)).

---

## Transfer Between iPhones

The whole wallet moves from one iPhone to another as one sealed file, handed over by the share sheet (AirDrop expected; any channel works). No server of the app's is involved. The protocol is in [Transfer.md](Transfer.md); what matters for security:

- **The wallet's keys never leave.** Neither Factor A, Factor B, the database ID nor the Secure Enclave key is in the file. The sending iPhone copies the unlocked wallet with `sqlcipher_export` into a new SQLCipher file under a random 256-bit transfer key (`UserDatabase.exportCopy`), and the receiving iPhone re-encrypts the copy under keys of its own, made for it.
- **Sealed to the receiving iPhone's memory.** The receiving iPhone makes a one-time P-256 key pair (`TransferSession`) and shows the public key and a random session ID as a code. The private key exists only in memory and goes when the transfer screen closes, when the import completes, or when the app ends. The sending iPhone seals the transfer key, the copy's length and SHA-256 and its card count, which the receiving iPhone doesn't rely on, to that public key with HPKE (DHKEM P-256, HKDF-SHA256, AES-256-GCM), binding the hash of the code and the file's header. A file intercepted on the way, or kept by the channel that carried it, opens nowhere once that screen is gone.
- **Sending asks twice.** After the code is read, the sending iPhone asks to confirm sending to the iPhone just scanned, then authenticates the user (`LAContext`, `.deviceOwnerAuthentication`). The code carries no name of a device: a user who scans a code shown by someone else's iPhone sends the wallet there.
- **What leaves.** Everything in the user database: every card, archived ones too, their photos, extra pages and templates, and the wallet's settings. The master database stays. The sending iPhone keeps its cards.
- **Files on the sending iPhone.** The copy and the sealed file are written to `tmp/Transfer/Sending/<UUID>/`; the sealed file with `.completeUnlessOpen` protection. The copy is deleted once sealed. The sealed file is deleted when the send screen closes, when a lock takes the unlocked window down (the send screen runs in it), and at launch (`TransferFiles`). What the share sheet's destination keeps (Messages, Mail, Files) stays there, sealed.
- **Receiving.** The file opens in the app through its own document type (`com.olegdreyman.IDWallet.transfer`, extension `cardholdertransfer`); iOS copies it into `Documents/Inbox`, which the app deletes once it has read it, and at launch. A file that comes by AirDrop is saved to Files' Downloads first, and iOS 17 and later open Files rather than the app (Apple's design, not a setting the app controls); the receiving screen tells the user to open it with Share › Cardholder. The file in Downloads stays there, sealed, until the user deletes it; it opens nowhere once the receiving screen's session is gone. The session ID must be the one on screen, the seal must open with the header as additional data, and the copy's length and SHA-256 must match before SQLite sees it (`TransferPackage.open`). The copy, still under the transfer key, is written to `tmp/Transfer/Receiving/<UUID>/` with `.completeUnlessOpen` protection and opened read-only, with `trusted_schema` off and `cell_size_check` on: `quick_check` must pass, its migrations must be this app's, applied in order, and its schema must equal what this app's migrations make at the copy's last one, every object compared and none left out by name, since SQLite loads an object of any name from a file, its own `sqlite_` prefix included (`UserDatabase.checkCopy`). The number of cards the screen asks about is counted in the checked copy, not taken from the sender. The read-only connection isn't also put in SQLite's defensive mode: `SQLITE_DBCONFIG_DEFENSIVE` is set only through `sqlite3_db_config`, which is variadic and can't be called from Swift, and GRDB has no wrapper for it. What it guards against (`writable_schema`, `journal_mode = OFF`, writes to `schema_version` or `sqlite_dbpage`) is writing, which a read-only connection can't do. A copy from a newer app asks to update this iPhone. The screen asks before anything is replaced: Import over no wallet or an empty one, Replace over one with cards or one that can't be opened. Before that, from the moment the code is up, it warns that receiving replaces the cards on this iPhone, archived ones included, counted when the screen opens while the wallet is unlocked, or uncounted over a locked wallet or one that can't be opened.
- **Import** (`UserDatabase.replaceWallet`). The copy is moved into `IDWalletDB/transfer-staging/` before anything of the wallet is touched, so a full disk stops the import with the wallet as it was. Then `user_db` is detached, the wallet's files and keys are deleted, new keys are made ([Keys and a New Database](#keys-and-a-new-database)), the session is unlocked with the new Factor A, the copy is re-keyed from the transfer key to the wallet's key (`sqlite3_rekey`), moved into place, the staging folder is deleted and `IDWalletDB/` is marked excluded from backup again. The re-key is the only writable connection to the copy before it is the wallet. It opens with `trusted_schema` off too, and only for a copy that passed the check: the import takes a `TransferReceiving.ReceivedCopy`, which only `TransferReceiving.open` makes, after `checkCopy`. Nothing in the copy's schema is then other than what this app's migrations make. Done opens the new wallet without a prompt, and its remaining migrations run then. A staging folder found at launch means an import didn't finish, and the wallet it replaced may be gone: launch deletes the folder, and the lock screen says the transfer didn't finish.
- **The receiving screen** is a window of its own above the lock screen and the wallet, so a lock under it doesn't end the transfer, and it keeps the screen awake while the code or the import is up. The code is no secret; the app-switcher cover covers it only while the wallet is unlocked under it.

---

## Automatic Lock

`UserDatabaseAutoLock` is created at app launch and observes `UIApplication` notifications:

| Event | Behavior |
|---|---|
| `didEnterBackgroundNotification` | Reads the delay chosen under Auto-lock in Settings (`AppSettings.autoLockDelay`: Immediately, 10 seconds, 20 seconds, 1 minute or Never; Never when nothing is stored. A settings row written before Never became the default carries 20 seconds, the default then, even if Auto-lock was never changed, since every write stores the whole row). With Never it does nothing more: it begins no background task and schedules no lock, so iOS suspends the app with `user_db` attached ([Never](#never)). Otherwise it begins a background task and schedules a lock after the delay on `@Dependency(\.continuousClock)`. Immediately locks at once. The deadline is fixed at the moment of the notification. The delay is read afresh each time, so a change applies from the next time the app enters the background. While `user_db` is not attached (locked, or an unlock still in progress), or if the delay cannot be read, it begins a background task, locks at once and again 20 seconds later (`UserDatabaseAutoLock.secondLockWhenDelayUnreadable`), and keeps the background task until then: an unlock still decrypting Factor A when the app enters the background finds the session locked at the first lock and attaches after it, and the second lock detaches it. |
| `willEnterForegroundNotification` | Cancels a pending delay whose deadline has not passed. A delay whose deadline has passed with its lock not yet started locks at once: iOS can suspend the app with the delay pending, when it gives no background time, and the app then returns past the deadline before the delay's timer has run. A lock that has already started runs to completion. |
| `protectedDataWillBecomeUnavailableNotification` | Locks immediately, unless the stored delay is Never. While `user_db` is not attached, or if the delay cannot be read, it locks. |
| Background task expiration | Locks immediately. |

A suspended app runs no code, so the lock must finish before suspension. The background task keeps the app running for the delay; if iOS ends background execution before the delay elapses, the expiration handler locks at that point. The app locks at the chosen delay or when background execution runs out, whichever comes first, so the effective delay is at most the background execution time iOS grants. The background task ends once the lock completes and the unlocked window has been released (below), with no further lock pending; at the expiration, as soon as the lock completes; or on returning to the foreground.

On the simulator (iOS 26.5, measured in two runs with temporary logging), `backgroundTimeRemaining` read `DBL_MAX` at `didEnterBackgroundNotification`, before and after the background task began, and 29.1 seconds one second later (second run). The expiration handler ran 26.8 and 26.5 seconds after the notification, with 3.6 and 4.0 seconds left, and the lock completed within 10 ms. With 1 minute chosen, the app locked at about 26.5 seconds there. A device was not measured.

Every lock the automatic lock is asked for runs its own [Lock Flow](#lock-flow), whose barrier does nothing when `user_db` is already detached, so no lock is skipped because another is under way. A lock whose `DETACH` throws is not tried again on a timer, and its background task ends like any other, so iOS suspends the app with `user_db` still attached on the write connection. A suspended app gets no notification and no expiration, so the `DETACH` runs again only once the user returns: at the next unlock, or at the next lock after that (the Lock button, or leaving the app, where a reader finds `user_db` not attached and locks at once). The wallet is down meanwhile ([Lock Flow](#lock-flow), step 5).

After the `DETACH`, the background task lasts until the unlocked window has been released, for at most 5 seconds (`UserDatabaseAutoLock.unlockedWindowReleaseTimeout`). iOS suspends the app as soon as the task ends, while `ContentView` takes the window down only once it observes the detach, and UIKit releases the window, and the wallet's cards with it, a moment after that ([Lock Screen and Wallet Presentation](#lock-screen-and-wallet-presentation)). `UnlockedWindowPresenter` keeps the window it puts up in `WalletPresentation.unlockedWindow`, a weak reference; nothing reports the release, so the lock checks it every 50 ms (`unlockedWindowReleasePollInterval`) on `continuousClock`. The wait is for the window that is up once that lock has detached: the user can return and unlock into a new one meanwhile, and a lock asked for then runs like any other and waits for the new window. A window that UIKit's keyboard tracking keeps is never released; it is emptied when taken down, so it holds no cards, and the wait runs to its limit. The expiration is the exception: iOS expects the background task to end once its handler has run, so the lock that runs then ends the task as soon as it has detached, and ends a wait already under way. The wallet can then still be in the suspended process ([Known Gaps](#known-gaps)).

There is no idle timeout while the app is in the foreground.

### Never

With Never, the default, nothing locks the wallet on its own: neither leaving the app nor the device locking. It locks when the user taps Lock, or when the process ends (a force-quit from the app switcher, termination by iOS, a crash, a restart), since the app launches locked. Until then, while the app is suspended in the background, the device locked included, Factor A (the session's `.unlocked(factorA:)`), the key material SQLCipher holds for `user_db` on its connections, and everything the wallet has loaded stay in the process's memory, and returning to the app shows the wallet with no authentication. The [app switcher cover](#app-switcher-privacy-cover) still goes up as the app leaves the foreground. The database files stay encrypted, so an offline copy of the device's data is protected as with any other choice. Never is stored in `user_db`, so it is read only while `user_db` is attached: an app that enters the background while still unlocking locks at once and again 20 seconds later, whatever is stored.

---

## Lock Screen and Wallet Presentation

While locked, the lock screen draws a fixed stack of five placeholder cards. Their number, shapes and shades are the same for every user and come from no stored data. The number of real cards is read only once `user_db` is attached, to decide which placeholders hand over to real cards.

`ContentView` presents the wallet as soon as `databaseConnectionStates` reports `user_db` attached. `WalletPresentation.isWalletPresented` tracks whether the wallet is presented. A wallet made on the setup page comes up without the lock screen, which first shows at the next lock ([First Launch](#first-launch)).

A lock whose `DETACH` throws still sets `databaseConnectionStates` to detached ([Lock Flow](#lock-flow), step 5), so `ContentView` takes the wallet down as for any lock. The lock screen's unlock then finds the session `.locking` and runs the Lock Flow first ([Unlock Flow](#unlock-flow), step 1): it detaches the write connection, or fails, before it asks for authentication.

Everything shown while unlocked lives in a window of its own, `UnlockedWindow`: the wallet, a card's page pushed over it from Grid or List, everything either of them presents (a card shown full screen, the add-card, edit-card, export and Settings sheets, manual entry of a payment card and its colour picker, the scanner, the photo and file pickers, the share sheet, action sheets and alerts), and the copy toast. While `isWalletPresented` is `true`, `ContentView` shows `UnlockedWindowPresenter`, which puts the window up in the scene of the lock screen's window. It puts one up only while unlocked, so a scene that appears during a lock's animation gets none. When `isWalletPresented` becomes `false`, SwiftUI removes the presenter, and the presenter takes the window down; a lock with anything open takes it down earlier (below). No screen has lock code of its own.

Taking the window down (`UnlockedWindow.remove()`) ends editing in it, hides it, sets its `rootViewController` to `nil`, gives touches, keys and accessibility back to the lock screen, makes the lock screen's window key, and, unless the window was locked first, posts a VoiceOver screen change, so VoiceOver moves to the lock screen after a removal at once or a removal alone; a locked window's stack posts its own at the lock. Clearing the root releases the wallet, the page and everything presented in the window. It then deletes every exported file (`CardExportFiles.removeAll()`), which also stops a write in progress (see [Exporting a Card](#exporting-a-card)). The scanner still gets `viewWillDisappear`, the only place it turns the idle timer back on (tested with an injected camera preview, and in the app on the simulator through an automatic lock with the scanner open; neither observes the capture session's stop or the torch). The window holds no other reference to them: UIKit's keyboard tracking can keep a window that used a keyboard layout guide after the app has let go of it, and such a window is left hidden, with no root view controller. The photo and file pickers and the share sheet run out of process and are taken down by the system, which keeps the controller that presented one of them a while longer: 1.0 to 1.3 seconds after the window was gone, in three measurements each on the simulator, for the photo and file pickers with the add-card sheet as the presenter. With the add-card sheet as the presenter, the wallet, its cards and a pushed page do not wait for this. A picker opened from a passport's + is presented by the wallet itself, over the stack or the card's page. Edit card and a passport's + present the camera or a picker only while their window is shown and nothing is presented over them (`UIViewController.canPresentScan`), so nothing of theirs opens in a window a lock has hidden. The same check stops the scan flow that a picked photo or file starts, from the add-card sheet as from Edit card and a passport's +, so a picker that closes after a lock does not bring the scan flow up in the hidden window, where Vision would read the photo out of sight. Within a scan flow, a photo or file picked to replace one pushes Adjust corners only while the flow's window is shown (`UIViewController.isInShownWindow`): a push does not wait for the picker to finish closing, so only the hidden window stops it.

The window sits below the lock screen's window (`UIWindow.Level.normal - 1`) while the cards move between the wallet and the placeholders, so that the lock screen's pocket covers them, and is raised above it (`.normal + 1`) once the unlock animation (`LockedCardStackGeometry.unlockTransitionDuration`) has ended, so that its full-screen presentations set the status bar. A lock cancels a raise still to come, and an unlock before the window is taken down schedules it again. The lock screen's root view is cleared of its background so the window shows through; while the presenter has no window up, its own view paints the app's background instead. While unlocked, the lock screen's window takes no touches and is hidden from accessibility. From the moment of a lock, the unlocked window takes no touches and is hidden from accessibility, editing in it has ended so no keyboard stays up, and the lock screen's window is key and takes touches.

On a lock in the foreground with nothing open over the wallet, the window stays up for `LockScreen.walletRemovalDelay` (0.5 seconds) after `user_db` is detached, so the cards can animate back into the placeholder stack. During that time:

- The window is below the lock screen's window from the moment of the lock.
- The wallet keeps the card data it had already loaded, including images.
- Touches and keys go to the lock screen, and the window is hidden from accessibility, so VoiceOver cannot reach card labels.
- `isWalletPresented` stays `true`, which keeps the [App-Switcher Privacy Cover](#app-switcher-privacy-cover) active.

On a lock in the foreground with anything open over the wallet, a presented screen at any depth, a card's page pushed from Grid or List, or a push or pop in progress (`UnlockedWindow.isShowingMoreThanWallet`), `UnlockedWindowPresenter` takes the window down as soon as the lock reaches it, without the cards' animation: anything open over the wallet is taken down at once. Left below the lock screen for the cards' way back, it would show through the lock screen's transparent area until the removal; on iPhone it also covers the cards, so their way back would not show. A pop counts through the navigation controller's transition coordinator, since UIKit takes the page out of `viewControllers` as the pop starts, while the page is still on screen. Only the lock screen animates. The lock button is in the wallet's header, which an open screen covers or blocks, so such a lock comes from elsewhere: another of the app's scenes, or possibly an automatic lock that `ContentView` observes after the app has started returning to the foreground.

On a lock while the app is in the background (automatic lock, device lock), `ContentView` sets `isWalletPresented` to `false` as soon as it observes the detach, without the animation, and the window is taken down with everything in it and the exported files are deleted. If the app enters the background while the lock animation is still running, the window is taken down at that point. The check is on `UIApplication.applicationState == .background` rather than on the scene being inactive: the scene is also inactive while the authentication prompt is up, and a lock right after an unlock still animates.

---

## App-Switcher Privacy Cover

`AppSwitcherPrivacyCover` is created at app launch. On `UIScene.willDeactivateNotification` (and, in one case below, `UIScene.didEnterBackgroundNotification`) it shows an opaque window (the app's background color with a lock symbol) above all other windows of that scene, including presented sheets, at window level `.alert + 1`. On `UIScene.didActivateNotification` it fades that scene's cover out over 0.15 seconds and then hides it.

The cover appears without animation. A fade-in would leave the content partly visible in the live app-switcher view, and possibly in the background snapshot, for the length of the fade. The fade-out has no such cost: it starts only once the scene is active again.

The scene deactivates before it enters the background, so the cover is already in place when the app switcher renders the app and when iOS takes the background snapshot. Deactivation also happens for Control Center, Notification Center, and system alerts, so the cover appears there too.

On deactivation the cover is shown while `WalletPresentation.isWalletPresented` is `true`, that is, while the unlocked window is up, while `databaseConnectionStates` reports `user_db` attached, and while the encryption session is unlocked, that is, once an unlock is past its authentication prompt and the wallet is about to be presented. This includes the lock animation that runs after the detach (see [Lock Screen and Wallet Presentation](#lock-screen-and-wallet-presentation)). The locked screen is not covered.

The authentication prompt during unlock deactivates the scene as well, while `SecKeyCreateDecryptedData` is still waiting for it, so the session is `.locked` and nothing is attached: the prompt never brings up the cover. The attach completes while the prompt is still dismissing, before the scene becomes active again, and the wallet is presented only then, so the unlock animation stays visible.

A deactivation after the prompt, while the unlock still opens and attaches `user_db` (the user opens the app switcher or Control Center right after authenticating), finds the session unlocked, so the cover goes up and the wallet is presented under it. A deactivation that comes while the prompt is still dismissing, before the scene has become active again, posts no `willDeactivateNotification` once the session is unlocked, since the scene never became active in between: an unlock that completes then presents the wallet uncovered in the live app switcher or behind Control Center until the scene becomes active or enters the background. Whether iOS lets that happen was not checked: the simulator shows no prompt. On entering the background, the cover is shown on the same conditions as on deactivation, so the background snapshot never shows the wallet.

Send's own authentication prompt (`TransferSending`, `.deviceOwnerAuthentication`) runs inside `AppSwitcherPrivacyCover.withoutCoverOnDeactivation`, so the deactivation it causes brings up no cover: the user is in front of the prompt, and the screen behind it is the send question, a full-screen page with the card count and no card. If the user opens the app switcher or Control Center while that prompt is up or still going away, the scene is already inactive and posts no further deactivation, so the live app switcher shows the send screen uncovered until the scene becomes active again or enters the background: the question, then "Preparing", the share sheet with the file's name and AirDrop's recipients, or the "Couldn't prepare the cards" alert, none of which shows a card. Entering the background during the prompt still brings up the cover, so the background snapshot is covered.

---

## Clipboard

Everything the wallet copies goes through `UIPasteboard.setSensitiveString(_:)`: the card number from a long-press on an open card, and any field from the open card's details tray (for payment cards the number, expiry, security code and name; for identity documents the document number, name, date of birth, date of issue and expiry; for passports the passport number, surname, given names, personal number, date of birth, date of issue, expiry and authority; for driving licences the licence number, name, date of birth, date of issue and expiry; for vehicle registrations the plate number, VIN, make, model, owner and issuing country; for other cards the title and number; for all of them, any field the user added with Copyable turned on). The add-card details typing field and both New field text fields inherit `SensitiveTextField`, whose Copy and Cut actions send only the selected text through the same helper. Cut deletes the selection through native text editing without first writing a plain clipboard item. The helper sets the item with an `expirationDate` after the time chosen under Clear clipboard in Settings (`AppSettings.clipboardLifetime`: 30 seconds, 1 minute, 2 minutes or 5 minutes; 1 minute unless changed), read from `user_db` at each copy, counted from `@Dependency(\.date.now)` (`UIPasteboard.sensitiveStringExpirationDate()`). If the time cannot be read, the item gets 30 seconds, the shortest choice. iOS removes the item at that time even if the app is suspended or terminated. A changed time applies from the next copy; an item already on the clipboard keeps the expiry it was copied with.

Universal Clipboard is intentionally kept: the item is not marked `localOnly`, so it reaches the user's other devices signed into the same Apple Account until it expires. The clipboard is not cleared when the wallet locks.

The share sheet's own Copy action, offered when exporting a card, does not go through this helper: the app sets no expiration on what it copies, and it stays after the exported files are deleted and after the app ends; see [Exporting a Card](#exporting-a-card).

---

## Keyboards

The app rejects keyboard extensions: `AppDelegate`, installed through `UIApplicationDelegateAdaptor` in `IDWalletApp`, returns `false` from `application(_:shouldAllowExtensionPointIdentifier:)` for `.keyboard`, and `true` for any other extension point. Every text field in the app therefore takes the system keyboard, and a keyboard from another app that the user has installed, such as Gboard or SwiftKey, is not offered in it. Such a keyboard would otherwise receive the card values typed into the app, card numbers and security codes included, and with Full Access could send them off the device: none of the card fields uses secure text entry, and iOS falls back to the system keyboard on its own only for secure text entry and phone-pad fields. This lies outside the [threat model](#threat-model), which does not cover code the user has installed. Rejecting keyboard extensions is a choice about what users can type with.

---

## Adding a Card

When you choose an existing photo or file, the original stays in Photos (including iCloud Photos) or Files, outside Cardholder’s encrypted database. The processing and storage described below apply to the data Cardholder receives.

Photos come from three sources:

- **Camera** (`CaptureSessionManager`): video frames go to Vision rectangle detection and are not kept. For a passport's photo page, Vision also reads the text in the frames on device (`PassportFrameReader`), one frame at a time on a queue of its own; frames that arrive during a read are dropped. Nothing read from a frame is kept, apart from the photo page's two machine-readable lines from a read whose every check digit passes and which starts the auto capture: they wait in memory for that photo, go with it (`CapturedScanPhoto.machineReadableZone`), and are dropped if the capture fails or the camera starts afresh. A photo taken with the shutter carries no lines. Stopping the camera drops a read in progress, so a read can't take a photo after the camera screen disappears. A read in progress holds its frame until it ends, after a lock too. The photo comes from `AVCapturePhoto.fileDataRepresentation()` in memory and is not written to disk or to the photo library. The capture session stops when the camera screen disappears. The Auto capture switch is the one camera setting kept: it is stored in `user_db`'s `appSettings` row, read when a camera screen opens and written when the switch is tapped, both while unlocked.
- **Photo library**, through `PHPickerViewController`: it runs out of process and needs no photo library permission. Only the chosen photo reaches the app, which decodes it in memory. `ScanPhotoPicker` loads it in a task of its own and hands it over once the picker's dismissal completes, from the completion, which only awaits that task: if UIKit never calls the completion, the photo is released with it rather than kept by a task suspended for the life of the process.
- **Files**, through `UIDocumentPickerViewController` in open mode (`asCopy: false`): `ScanFileAccess` starts security-scoped access, uses `NSFileCoordinator` to read the selected PDF or image into `Data` without memory mapping, and releases access after the read (only if it started successfully). The app neither writes a sandbox copy nor modifies or deletes the provider's original. `ScanFilePages` creates PDFs with a memory-backed `CGDataProvider`, so a later full-size page render needs no file URL or provider access. Images are decoded and rendered upright in memory. Cancelling the picker starts no read. Cancelling or saving the scan flow requires no imported-file deletion.

Text is recognized on device with Vision's `VNRecognizeTextRequest`, on a background queue. The closure holds the photos until recognition ends; a lock does not cancel it, so after a lock the photos can stay in memory for the few seconds it takes. The app contains no networking code. Until the user taps Save, photos, recognized text and typed values exist only in memory. Review shows the photos as cut out until the user edits them. Rotate redraws a photo, and its edited copy when there is one, turned upright in memory; a photo cut out again from new corners is turned the same way. Edit (Enhance and its strength, Light, Contrast, Colour, Sharpness) makes an edited copy of each photo in memory: its screen works on copies at most 1000 px long, and Review makes the full-size copies. Review keeps each photo's edited copy under an ID the photo gets when it is cut out, not under the image's address, and drops a copy that is finished after its photo was removed or replaced, so a photo the user took away is never saved in another's place. Only the look chosen at Save, Original or Edited, is stored. The photo as scanned and the adjustments themselves are not stored. The full compressed PDF bytes remain in memory while its pages are needed; they are not zeroed on release. A PDF's page thumbnails are drawn off the main thread, one at a time on the file's own queue, only for the pages the page picker shows; a page scrolled past before its turn is not drawn (`ScanFilePages`). The file keeps the last 24 it drew, and the picker's cells hold the ones on screen and a few near it, so memory follows what is shown, not the document's length. Choosing a page, closing the picker or a lock, which takes the picker down with the window, cancels the queued drawings; only the one in progress finishes, holding its page until it ends. A page is drawn at full size only when it is chosen, on the same queue. Saving re-encodes each side as a JPEG (`ImageBlobAsset.jpeg`, quality 0.85), drawn at scale 1 with its long side at most 2400 px and never enlarged, and writes the sides, the card and its fields to `user_db` in one write; nothing else is written.

**Passports** keep more than two sides. Adding one is built: its photo page comes from the camera, a photo or Files, then any further pages from the camera or Photos, or from Files when the photo page came from Files (Edit card offers all three for a new page and for a page's replacement, and so does an opened passport's +), each with a kind and an optional name the user gives it, all held in memory until Save. The details screen recognizes the text on the photo page as it does on any card and reads the two machine-readable lines from it; the lines are left out of the text offered for picking, and the fields are filled from them. Vision gives up to ten readings of each line, and the first pair of readings that passes every check digit is used, or else the first pair that has the lines' format; Cyrillic and Greek letters that look like Latin ones are read as those. The camera reads its frames the same way. The dates in the lines are written in the device's numeric date format, with Gregorian years and the digits 0–9, and stored as that text. If that read finds no lines or fails a check digit, and the camera's lines passed every one, the camera's lines are used instead. Opening a passport, in the Stack or as its page from Grid or List, reads its extra pages from `walletCardExtraPages` while unlocked and keeps them current after any write to them, Edit card's or the +'s; their strip's thumbnails are made in memory, and only the shown page and its neighbours are decoded at full size. Closing the passport releases them. Present shows the pages the opened passport has loaded, decoding the shown page and its neighbours, and releases them when it closes. Closing either cancels its decodes and thumbnails; a lock releases them with the window without cancelling, so one in flight holds its page's JPEG and bitmap until it ends, as the camera's frame does. Edit card reads a passport's pages once as it opens, with thumbnails made in memory off the main thread, and its More pages changes only that copy until Save. If that read fails, Edit card shows no More pages, and Save leaves the stored pages as they are. A page added from an opened passport's + opens no Edit card: to title the new page, the + reads only the kinds and names of the passport's stored pages, not their photos; the new page's photo goes through the same scanner, picker and Files steps over the wallet or the card's page, is held in memory until Review's Save, and is then written alone, after the passport's other pages, in one write (`ExtraPageDraft.append`). A thumbnail being made holds its page's photo until it is done, a lock notwithstanding. A passport's photo page is its front photo in `walletCardFrontImages`, and its back table stays empty: Edit card offers a passport no back, and neither saving a new passport nor saving an edit writes one. Its extra pages (a spread, a facing page, a cover, a visa page or any other) are rows of `walletCardExtraPages`: each holds a kind, an optional name the user gave it and a photo, encoded like a side (`ImageBlobAsset.jpeg`). The passport's template holds its fields. The photo page's two machine-readable lines are read to fill them and are not stored; a passport the app draws for lack of a photo prints lines generated from its fields, with fillers in place of its dates. Earlier builds stored the lines in the template (`machineReadableLines`), normalized to capitals with spaces removed, when every check digit in them passed. The lines repeat the passport number, the names, the dates of birth and expiry, the nationality, the sex and any personal number. A passport saved by one of those builds keeps that key in its template's JSON, encrypted with the rest of `user_db` and read by nothing, until an edit rewrites the template without it; a transfer carries the key with the rest of the database. Saving a passport writes its photo page, its extra pages, its template and the card in the same single write.

Read failures are reported through `withErrorReporting` with the underlying Foundation error attached, which usually names the picked file's path; IssueReporting logs the report to the unified log as a private value. The source file remains wherever the user stored it.

What a lock does to an open add-card flow is described in [Lock Screen and Wallet Presentation](#lock-screen-and-wallet-presentation).

Editing a stored card (`CardEditNavigationController`, over the wallet as a sheet) opens its saved fields and photos in memory: the sheet shows the card's stored data, so a lock removes it with the unlocked window. Text on the stored photos is recognized again on device, the same as when adding. A replacement photo goes through the same scanner, picker and Files steps as in the add flow, and exists only in memory until Save. Nothing is written before Save. Save is one `user_db` write: it updates the card's template, rewrites a front photo only if it was replaced, and replaces, inserts or deletes the back photo; for a card with extra pages it deletes the pages taken out, inserts new ones, updates the kind, name and order of the rest and rewrites a page's photo only if it was replaced. The photos are re-encoded as JPEG before the write starts, so a failed encoding writes nothing. Save stays disabled while a card number the user typed or picked cannot be read, and a new field cannot take the title of a field already on the card, so no value is stored empty or overwritten without the user seeing it. A date is never checked: it is stored as the text typed or picked, and a date stored by an earlier build, as day-month-year, stays as stored until it is edited. Text still being typed is checked when Save is tapped, after it is committed, not while it is typed. Typed or picked text that tidies to nothing, such as letters for a card number, leaves the field as it was. A country field takes any value: one that names or codes a country is stored as that country, and any other, such as a code for the United Nations or for a stateless person, is stored as entered. Fields the user did not change keep their stored values, and the template's colours are carried over unchanged. Saving an edit rewrites the template, so the machine-readable lines an earlier build stored with a passport are dropped then. The card's own row in `walletCards` (its id, type, order and dates) is not written. Like deleting, an edit overwrites values and replaces or removes photos in place: the app sets no `PRAGMA secure_delete` and never runs `VACUUM`, so the previous values and photos can remain in freed pages of `user_db.sqlite`, encrypted like the rest of the file.

A payment card can also be typed in with no photo (`ManualPaymentCardViewController`, from "Enter manually"). What is typed stays in memory until Save, which writes the card and its template to `user_db` in one write; no image is stored for it, and the wallet draws the card from the template. Every detail is typed in one `SensitiveTextField`, shown under the card while a detail is open, so Copy and Cut from it expire like every other copy; the list of details shows them as labels, which offer no copy. Editing such a card opens the same screen over the wallet as a sheet, filled from the stored template, and Save writes the template back; a lock removes it with the unlocked window. The system colour picker it can open (`UIColorPickerViewController`) is given only the card's colour and returns only a colour; whether it runs in the app's process is not verified, and a swatch the user saves in it is kept by the system, outside the app. A colour from it that lies outside sRGB is stored as the nearest sRGB colour.

Deleting a card removes its row, and its images, extra pages and template go with it through `ON DELETE CASCADE`. The app sets no `PRAGMA secure_delete` and never runs `VACUUM`; any freed pages that remain in `user_db.sqlite` are encrypted like the rest of the file.

---

## Exporting a Card

Exporting takes a card's photos out of the encrypted database, as files, through the system share sheet only. Export sits in an opened card's details tray, in the Stack and on the Grid and List card page. It is disabled for a card with no front photo, or with one that does not decode (its stored size is zero); a template face drawn by the app is never exported.

**What leaves.** Only the stored photos: the JPEG sides the add or edit flow saved (`ImageBlobAsset.jpeg`). No typed details, no watermark. The card's title, which the app makes from its details when it is shown (bank and card name, document type, issuing country, make and model, or an other card's title), travels only as the file name (`/`, `:` and control characters such as a newline become `-`, a leading dot becomes `-` so the file is not hidden, and the title is cut so the name fits: at 240 bytes, or, for a passport page exported as an image of its own, at 250 bytes less the page's part, which can leave 129), plus "Front" or "Back" for one side of a two-sided card; recipients see it. The user picks Sides (Front and Back, Front, Back), Format (JPEG, PNG, PDF), Layout (Separate or Combined) and, for PDF, the page size (A4, US Letter, US Legal, or Original Size, offered only while each side gets a page of its own; combining the sides while it is chosen returns to the region's page size). Sides open on Front and Back every time. Format, Layout and page size open on the last ones the user chose, stored in `user_db`'s `appSettings` row (`exportFormat`, `exportLayout`, `exportPageSize`) when the user picks one, both while unlocked; until a page size is chosen, the sheet opens on the region's, and a stored Original Size opens on the region's where it is not offered, without being overwritten. A page size the sheet falls back to is not stored. Nothing else about an export is stored: not the card, the sides, the pages or the files.

- Separate JPEG, and a single side as JPEG, is the stored bytes, unchanged. PNG is the same pixels re-encoded. Both keep the photo's square corners, and so does an Original Size PDF page.
- Paper pages and the combined image draw each photo with square corners unless Rounded corners is on in Settings (`AppSettings.roundsExportCorners`, off unless changed, read as the export sheet opens). With it on, each photo is clipped to rounded corners, with a radius of 16/370 of the photo's long side, the wallet's proportion, and at most half its short side.
- The combined image draws both sides on white with `UIGraphicsImageRenderer` at scale 1 in the standard range, so it is 8 bits a channel, and encodes it as JPEG at quality 0.85 or as PNG. With rounded corners on, the clipped corners are white pixels.
- A PDF (`UIGraphicsPDFRenderer`) holds the photos as images on A4, US Letter or US Legal pages, or, at Original Size, one photo per page with no margin and the page at the photo's pixel size in points. A card's sides whose width-to-height ratios are within 1% of each other all get the narrowest side's page, and a wider photo is drawn to fill it with all its pixels; a passport's pages keep their own sizes. The PDF has no text layer, and no title, author or keywords set by the app. A rounded clip only hides the corners: each page holds the whole photo, at its stored pixel size (checked: 3600 × 2272 image objects for 3600 × 2272 photos, stored before the 2400 px cap, when photos were drawn at the screen's scale). Quartz adds its own document metadata, such as the producer and creation date; which keys is unverified.
- Every stored photo is redrawn into a new bitmap and encoded with `UIImage.jpegData` (`ImageBlobAsset.jpeg(_:)`), so none of the source photo's metadata (location, camera, capture time) carries over. Which technical tags the encoder writes is unverified. The app keeps no original import beside them.

**A passport's pages.** For a passport, a Pages row takes the place of Sides. Its pages are its photo page (the front photo) and its extra pages, read from `walletCardExtraPages` in one `user_db` read as the export sheet opens, while unlocked, and held in memory with the sheet. The Pages screen lists them with thumbnails made in memory off the main thread, each holding its page's photo until it is done, a lock notwithstanding, and checks the chosen ones; the sheet opens on the photo page alone every time, and at least one page stays chosen. Only the chosen pages' stored JPEGs leave, in the passport's order, under the same rules as a card's sides: separate JPEGs are the stored bytes, and the combined image and paper PDF pages draw them with square corners, or, with Rounded corners on, clipped to rounded corners. Every page then gets the photo page's radius, 16/370 of its width, a portrait page too, at most half its short side. On paper, two landscape pages in a row share a page and a portrait page gets one of its own. A PDF or a combined image is named with the passport's title only; a page exported as an image of its own adds the page's title, which is the name the user gave it or its kind, cut to 120 bytes. Titles can repeat, so a name already used in the same export, compared ignoring case and Unicode normalization, gets " 2", " 3" and so on after the page's title, within its 120 bytes, and no file replaces another. A page whose photo does not decode is left out and reported. The page names the user typed reach recipients only through those file names.

**Before Share.** The export sheet shows a live preview drawn in memory from the stored photos by the same layout code as the files. Nothing is written to disk until Share is tapped. The decoded photos are released with the sheet and are not zeroed.

**Temporary files.** Share writes the files to `tmp/Export/<random UUID>/` with `.completeFileProtection` (`CardExportFiles`), then presents the share sheet (`CardExportShareSheet`, a `UIActivityViewController`) with the file URLs. Encoding and writing run off the main thread (`CardExportFiles.write`, `@concurrent`). Share is disabled, with an activity indicator, from the tap until the share sheet is up, and so are the options, so the files written are the ones for the options at the tap. The share sheet holds the files. A second Share while the files are written or the sheet is up does nothing, so no set of files replaces another. They are deleted:

- when the share sheet is released after it closes, completed or cancelled, whatever its completion reports. An action cancelled inside it, which leaves the sheet up for another choice, keeps the files. In the simulator, cancelling Save to Files left the sheet up and the files on disk, and Copy from the same sheet then completed, closed both sheets and deleted the files; cancelling Print closed the sheet, and the files were deleted. A completed share also closes the export sheet, and closing the export sheet releases a share sheet still over it;
- when a write fails: the folder goes with whatever was written before the failure, and the share sheet does not open;
- when the export sheet closes or the app locks while they are written. The export sheet cancels the writing task once it has disappeared, so a swipe-down that springs back keeps the Share. That cancel comes on a later turn of the main thread than the close or the lock (seen in the close and lock tests), so a lock does not rely on it: `CardExportFiles.removeAll()` counts each call, Share reads the count when it is tapped, and a write that finds the count moved since then stops as a cancelled one does, whatever made the call. A cancel or a `removeAll()` before or during encoding writes nothing, and one during writing makes the task delete what it wrote before it returns. A write that fails because `removeAll()` deleted its folder reports no error. A write that passed its last check before `removeAll()` creates its folder again and puts its files down after the removal; they go when that write ends, or, if iOS suspends the app in between, when the app runs again ([Known Gaps](#known-gaps)). A sheet that is closing or off screen opens no share sheet, and the files it gets back are deleted as they are released;
- when a lock takes the unlocked window down (`UnlockedWindow.remove()`), in the foreground at once since the export sheet is open, in the background when `ContentView` observes the detach: it deletes all of `tmp/Export`, because a share sheet the lock took down may never call its completion;
- at launch, before database setup (`IDWalletApp.init`), for anything left when the app ended without a lock: a crash, a force-quit, termination by iOS or power loss ([Known Gaps](#known-gaps)).

Until one of those, the files are plaintext on disk, readable only while the device is unlocked. File protection is not enforced in the simulator, so it is set but not tested there. Printing may read the files after the share sheet reports completion, and the deletion could cut a print job short; unverified on a printer.

**The share sheet.** Assign to Contact and Add to Reading List are excluded; every other action the system and installed apps offer stays, including third-party share extensions, which receive the files and may upload them. That is the user's explicit choice: the app adds no networking and sends nothing itself. Save Image puts the photos in Photos, which iCloud Photos may sync; it needs `NSPhotoLibraryAddUsageDescription`, which the app declares. Checked in the simulator: two image file URLs offer "Save 2 Images" without a `UIImage` item, and saving them asks for add-only Photos access with the declared text, then adds both sides to Photos as JPEGs at their stored size. What an action already finished (saved to Photos or Files, sent, printed) stays where it went.

**Copy.** The share sheet's Copy action is kept. It is the system's, not `setSensitiveString(_:)`: the app sets no expiration on what it copies, unlike the app's own copies ([Clipboard](#clipboard)), so it is expected to stay until something replaces it. No API reads an item's expiration, so this is unverified.

Checked in the simulator (iOS 26.5) with one side of a card:

- Copy put one item on the clipboard: `com.adobe.pdf`, `public.png` or `public.jpeg`. Earlier, two images showed as two `public.jpeg` items.
- After Copy closed the share sheet and `tmp/Export` was empty, pasting into Messages gave the whole PDF (495 KB) or the card image. It still did after IDWallet was terminated.
- So **the card's photos stay on the clipboard after the exported files are deleted and after the app ends**, and can stay until something else is copied.
- `simctl pbinfo` lists these items as "Promised", and it lists plain text set with `simctl pbcopy` the same way, so that word does not tell where the data is held.

The items are expected to reach the user's other devices through Universal Clipboard (unverified), and a lock does not clear them.

**Lock.** A lock takes the export sheet and the share sheet over it down with the unlocked window, at once (see [Lock Screen and Wallet Presentation](#lock-screen-and-wallet-presentation)), with any action open inside it (a Mail draft, Files, Print options). Whether an action keeps a draft or finishes on its own is unverified on a device.

---

## New Connection Attachment (`prepareDatabase`)

Each new connection created by the master `DatabasePool` runs a `prepareDatabase` callback:

```swift
configuration.prepareDatabase { db in
    try #sql("PRAGMA temp_store = MEMORY").execute(db)
    try setupDatabaseConnectionState(db, schemaName: schemaName)

    if let attachUserDatabasePath = attachUserDatabasePath(forSchema: schemaName),
       DatabaseEncryption.canAttachDatabase(forSchema: schemaName) {
        try performUserDatabaseAttach(db: db, userDatabasePath: attachUserDatabasePath, ...)
    }
}
```

Attach paths are kept per schema name behind an `OSAllocatedUnfairLock`. If the session is locked (or no attach path is set), the user database is not attached. If unlocked, the same `ATTACH ... KEY` flow runs for the new connection. Because unlock and lock transitions both call `invalidateReadOnlyConnections()`, existing connections are never patched in place — they are replaced.

---

## Read Connection Invalidation

SQLite `ATTACH` state is per connection. Any attached read connection that survives a lock is a usable decrypted database handle, so the design depends on read invalidation being deterministic. In GRDB 7.10.0 (SQLCipher fork):

- `barrierWriteWithoutTransaction` runs inside the reader pool's barrier, which waits until no read connection is checked out and blocks new checkouts until the barrier completes.
- `invalidateReadOnlyConnections()` removes every connection from the reader pool, including persistent read-only connections.
- A removed connection is closed (`sqlite3_close_v2`) when its `SerializedDatabase` is deallocated.

Both transitions call `invalidateReadOnlyConnections()` inside that barrier, so no read connection is in use while the pool is cleared. A lock also calls it just before its barrier, because a cancelled task skips the barrier's closure ([Lock Flow](#lock-flow), step 3); connections in use then are closed when their reads end.

---

## Raw ATTACH SQL

Both raw keying paths live in `Persistence.SQLite` and use raw SQLite bindings, not StructuredQueries.

`attachEncryptedDatabase` keys an attached schema:

```swift
let sql = "ATTACH DATABASE ? AS \"user_db\" KEY ?"
try sqliteStep(connection, sql: sql) { statement in
    sqlite3_bind_text(statement, 1, path, -1, SQLITE_TRANSIENT)
    sqlite3_bind_text(statement, 2, keyLiteral, keyLength, SQLITE_STATIC)
}
```

`keyLiteral` is the raw-key literal buffer (`x'...'`), bound as text with `SQLITE_STATIC` so SQLite does not keep its own copy. This is safe because `sqliteStep` finalizes the statement before returning, while the literal buffer is still alive. `sqlite3_key` cannot be used here because it keys the connection's main database; an attached schema must be keyed through `ATTACH ... KEY`.

`ATTACH` verifies the key. With a key that does not decrypt the file, SQLCipher fails the `ATTACH` itself with `SQLITE_NOTADB` ("file is not a database") and attaches nothing: `PRAGMA database_list` lists the same schemas as before. `attachEncryptedDatabase` throws `DatabaseEncryption.Error.wrongKey(schemaName:)` for it, mapped by `Persistence.SQLite.mappingNotADatabaseToWrongKey`, which the standalone pool's open in [Unlock Flow](#unlock-flow) step 3 uses too; the same code is what SQLite returns for a file that is not a database at all. With the right key, the `ATTACH` succeeds and the attached schema reads. A read connection whose attach fails this way never joins the pool: GRDB closes a connection whose `prepareDatabase` throws (`SerializedDatabase.init`, GRDB 7.10.0), and the read that asked for it throws `wrongKey`. This was seen in a probe against the app's SQLCipher build (SQLite 3.53.1, the xcframework's macOS slice) and in `RawKeyLiteralTests` and `UserDatabaseLockTests` on the iOS simulator. A file that does not exist yet is created by `ATTACH` and has nothing to check a key against; the user database always exists by then, since [Unlock Flow](#unlock-flow) step 3 creates and migrates it.

`keyMainDatabase` keys the standalone user database open (for migrations) with `sqlite3_key`:

```swift
sqlite3_key(connection, keyLiteral, keyLength)
```

---

## Connection State Tracking

A `TEMP` table in the master database tracks attachment state for UI and routing:

```sql
CREATE TEMP TABLE "databaseConnectionStates" (
    "schemaName" TEXT NOT NULL PRIMARY KEY,
    "isAttached" INTEGER NOT NULL DEFAULT 0,
    "generation" INTEGER NOT NULL DEFAULT 0
) STRICT
```

`generation` increments on every attach and detach. This table is a UI/routing marker — it does not enforce security boundaries.

---

## Schema Summary

**Master database** (`master_db.sqlite`):

- No encryption.
- Hosts the persistent `DatabasePool`.
- Temporary: `databaseConnectionStates`.

**User database** (`user_db.sqlite`), attached as `user_db`:

- SQLCipher-encrypted.
- Tables: `walletCards`, `walletCardFrontImages`, `walletCardBackImages`, `walletCardTemplates`, `walletCardExtraPages`, `appSettings`.
- Schema: the first migration, "Create initial schema", creates every table. It merges the six migrations the test builds ran; on a database that ran all six it changes no table or row and only records its own identifier in place of theirs. On a database that ran only some of them, left by builds 11 and earlier (which lacked the archive migration) and never unlocked on build 13, it throws and GRDB rolls it back: unlocking fails and the database stays as it was. The second, "Drop 'title' column from 'walletCards'", removes the stored card titles (`ALTER TABLE … DROP COLUMN`, which leaves every other value in place); a card's title is made from its details when it is shown and is not stored. Titles stored before the migration can remain in freed pages of `user_db.sqlite`, like the previous values after an edit or a delete (the app sets no `PRAGMA secure_delete` and never runs `VACUUM`): they stay encrypted like the rest of the file, and each was made from details the card still stores. A transfer does not carry them, since `sqlcipher_export` copies rows, not pages. Nothing erases the database on a schema change (`eraseDatabaseOnSchemaChange` is off).
- `walletCardExtraPages`: a card's photos beyond its front and back, one row per page, with the card's id (`ON DELETE CASCADE`), the page's order, kind and optional name, and its JPEG, size and version. Its columns carry an `extraPage` prefix, as the image tables' carry theirs. Which kinds a card type offers is defined in code; only passports have any. It stays out of the `walletCardsWithImagesWithTemplates` view, so loading the wallet never loads extra pages.
- `appSettings`: a single row (`id` is always 1, enforced by a `CHECK`) holding the wallet's view (Stack, Grid or List), whether it groups cards by type, whether the scanner's Auto capture is on, the Auto-lock delay (`autoLockDelay`, in seconds, -1 for Never), the Clear clipboard time (`clipboardLifetime`, in seconds), whether exports round the card's corners (`roundsExportCorners`), and the Export sheet's last chosen format, layout and page size (`exportFormat`, `exportLayout`, and `exportPageSize`, null until one is chosen). With no row, every setting has its default. It is read and written only while `user_db` is attached, so the locked app does not know the wallet's view or grouping, and the lock screen shows the same placeholder stack whatever they are; with `user_db` not attached, [Automatic Lock](#automatic-lock) locks at once.
- Temporary view (per connection, after attach): `walletCardsWithImagesWithTemplates`.
- Temporary triggers (created on the write connection's attach only): auto `sortOrder`, `updatedAt` touch on cards and templates, image `size` calculation and `version` increment. For an extra page, both run only when its photo is inserted or replaced, not when it is renamed, re-kinded or reordered.

Functions and temporary views are left in place on `DETACH`. They are idempotent and connection-local. The temporary triggers are dropped and made again on every attach: SQLite keeps a temporary trigger when its table's database is detached but never fires it again, even after the database is attached again.

---

## Invariants

```text
No encrypted attachment without Factor A.
No Factor A after lock.
No usable SQLCipher attachment after lock.
No key made while a user database exists, except by a transfer's import, which replaces it.
```

```text
Locked app:
    database key cannot be derived
    encrypted database is not attached

Unlocked app:
    encrypted database is usable
    temporary SQLCipher keys are produced as needed for attachment
    plaintext exists during normal app operation

Compromised unlocked runtime:
    local encryption cannot fully protect the data
```

---

## Security Properties

**Protected against:**

- Offline theft of the database file — the SQLCipher key cannot be derived without Factor A.
- Copied app containers and copied encrypted Factor A blobs. Files imports create no app-owned plaintext copy. Export writes plaintext copies of a card's photos to `tmp/Export` only from Share, with complete file protection, and deletes them when the share sheet is released, on lock and at launch ([Exporting a Card](#exporting-a-card)). Copies left when the app ends without a lock stay until the next launch ([Known Gaps](#known-gaps)).
- Restoring the app container to a different device — the databases are excluded from backup, the Secure Enclave private key is non-exportable and device-bound, and all Keychain items are `ThisDeviceOnly`; a restored database opens nowhere and leads to the [Recovery Screen](#recovery-screen).
- A transfer file taken on its way — it is sealed to a key that exists only in the receiving iPhone's memory while its transfer screen is up ([Transfer Between iPhones](#transfer-between-iphones)).
- Extracting Factor A from the encrypted blob — it requires the Secure Enclave private key, which requires user presence.
- An attacker who has the app files but cannot satisfy user presence.

**Partially protected against:**

- Passive memory disclosure. The app's own copies of the derived key exist only around each attachment, except for the DEBUG trace in [Intentional Debug Behavior](#intentional-debug-behavior). SQLCipher itself holds key material inside every connection that has `user_db` attached, for as long as it stays attached. Factor A stays in RAM for the whole unlocked session. The Security framework returns the decrypted Factor A and every Keychain read (Factor B, the degraded Factor A, the database ID) in buffers the app releases without zeroing; the app's own copies, in buffers it allocates, are zeroed in place. No API lets the app zero the framework's buffers ([Known Gaps](#known-gaps)).

**Not protected against:**

- An attacker who can execute code inside the unlocked app process, including a malicious dependency.
- Runtime instrumentation (debugger, Frida, jailbreak function interception) that hooks Keychain, HKDF, GRDB, or SQLCipher key APIs.
- Reading plaintext after queries return, screenshots, or UI scraping while unlocked.
- An attacker who knows the device passcode and can satisfy user presence.
- Secure Enclave or OS-level vulnerabilities.
- A user who scans a transfer code shown by someone else's iPhone and confirms: the code names no device ([Transfer Between iPhones](#transfer-between-iphones)).

---

## Design Rationale

### Why the Secure Enclave is involved

A Secure Enclave private key is non-exportable: it cannot be copied out of Keychain or the filesystem, only used through system-mediated operations. Requiring `userPresence` on it means Factor A cannot be recovered unless the user authenticates locally.

Secure Enclave P-256 keys support signing and key agreement, not arbitrary decryption. The ECIES algorithm used here is a supported `SecKey` key-agreement-based scheme, so "decrypting" Factor A is a genuine Secure Enclave private-key operation.

### Why Factor A is not stored directly

A Keychain item protected by `userPresence` would make Secure Enclave involvement weaker and implicit. With the chosen model, the long-term authority is a non-exportable, device-bound key; the stored blob is useless without it, and only a user-presence-gated private-key operation can recover Factor A.

### Why Factor B exists

Factor B is a second local secret independent from the Secure-Enclave-gated one. The final key requires both the user-presence-gated unlock path and a device-local Keychain secret, and Factor B allows the key to be re-derived per attachment instead of being kept for the whole session.

### Why Factor B does not require user presence

`DatabasePool` may open a connection at any time while unlocked. If Factor B required biometrics, the user could be prompted mid-operation, violating the one-prompt-per-session goal. The user-presence gate belongs to Factor A at session unlock.

### Why derive per attachment

A cached final key would exist in app memory for the whole unlocked session. Per-attachment derivation limits it to the write connection's attach at unlock and to read connections created while unlocked. This helps against passive memory disclosure, crash artifacts, and accidental retention. It does not help against hooks or code execution inside the process.

### Why keep Factor A in memory

One prompt per session means some authority must survive the Secure Enclave operation so connections can be opened without prompting again. Factor A is that authority. It is preferable to keeping the final key because Factor A alone cannot open the database without Factor B.

### Why detach instead of destroying the `DatabasePool`

SQLCipher keeps key material inside open connections; wiping the app's copy does not make an attached connection unusable. Destroying the pool would be the simplest way to release that state. The design instead keeps the pool alive and relies on deterministic write-connection `DETACH` plus deterministic read-connection invalidation (see [Read Connection Invalidation](#read-connection-invalidation)).

### Why SQLCipher raw-key syntax

The derived key is random bytes that may contain invalid UTF-8 or zero bytes, so it cannot be passed as a passphrase string. `x'<64 hex characters>'` gives SQLCipher the exact 32-byte key in a UTF-8-safe form and skips the passphrase KDF. It still creates a temporary textual representation, so the literal buffer is kept local to the keying call, never logged, and wiped where the APIs allow. StructuredQueries / `#sql` is not used for the key because it does not guarantee what SQLCipher receives.

---

## Device-Bound Design

The Secure Enclave private key uses `ThisDeviceOnly` accessibility and is non-exportable, and Factor B and the database ID are `ThisDeviceOnly` Keychain items. The databases are excluded from backup ([Backups](#backups)); a database restored anyway, without its keys, cannot be opened there and leads to the [Recovery Screen](#recovery-screen).

The cards move to another iPhone only through a transfer, which re-encrypts them under the other iPhone's own keys ([Transfer Between iPhones](#transfer-between-iphones)). Losing the iPhone, or its Secure Enclave key, as erasing and restoring the same iPhone does, without having transferred the cards loses them: there is no recovery. There is no escrow and no key rotation.

---

## Not Yet Implemented

- **Logout and idle-timeout lock triggers.** The app has no logout. An idle timeout while in the foreground is intentionally not implemented. Manual lock, backgrounding, and protected data becoming unavailable are covered by [Automatic Lock](#automatic-lock).
- **Recovery.** Cards on a lost iPhone, or one whose Secure Enclave key is gone, can't be recovered.

---

## Known Gaps

Deviations of the current code from the design above:

- **A failed `DETACH`.** After a lock whose `DETACH` failed ([Lock Flow](#lock-flow), step 5), the session is `.locking` and no key can be derived, the read connections are gone and the wallet is down behind the lock screen, but the write connection keeps `user_db` attached, with the key material SQLCipher holds for it. Nothing retries on a timer and iOS suspends the app that way; the `DETACH` runs again only when the user returns and unlocks, or locks again ([Automatic Lock](#automatic-lock)). No way to make the `DETACH` fail is known in the app. If only the `databaseConnectionStates` update after a successful `DETACH` throws, the session is `.locked` but the wallet stays on screen with the cards it already loaded.
- **Unlock completing while the prompt dismisses.** If the scene stays inactive from the authentication prompt on, because the app switcher or Control Center opens while the prompt is still dismissing, the unlock presents the wallet with no deactivation to cover it, and the wallet appears without a cover in the live app switcher or behind Control Center until the scene becomes active or enters the background ([App-Switcher Privacy Cover](#app-switcher-privacy-cover)). Not verified on a device.
- **Teardown relies on SwiftUI.** The unlocked window is taken down from `UnlockedWindowPresenter.dismantleUIView` (or by a lock with something open). If SwiftUI drops the presenter without dismantling it, for example when a scene disconnects, `remove()` does not run, and a window that UIKit keeps alive (keyboard tracking) keeps its root and the wallet in it. Not verified either way.
- **Out-of-process pickers and share sheet.** The photo and file pickers and the share sheet are taken down by the system after the unlocked window, and until then the controller that presented one, such as an add-card or edit-card flow with its photos or the export sheet, stays in memory; a picker opened from a passport's + is presented by the wallet itself, which the tests found released at once ([Lock Screen and Wallet Presentation](#lock-screen-and-wallet-presentation)); exported files are deleted at the lock regardless. For the photo and file pickers this was 1.0 to 1.3 seconds after the window was gone, in three measurements each on the simulator.
- **Menus and the copy toast during the cards' way back.** A button's `UIMenu`, such as a card's or the header's, is drawn in the unlocked window rather than presented, and the copy toast is part of the wallet's view, so neither counts as open over the wallet. A foreground lock with one of them showing takes the cards' animated path, and the window stays below the lock screen for `walletRemovalDelay` (0.5 s), where they can show through the lock screen's transparent area. They show labels only: menu titles, and a toast naming the copied field, such as "Card number copied" or a custom field's name, never a value. Whether a menu stays up once its window is lowered below the lock screen is not verified.
- **Wallet teardown after an automatic lock.** After the `DETACH`, the background task lasts until the unlocked window has been released, for at most 5 seconds, and not at all for a lock at the background task's expiration ([Automatic Lock](#automatic-lock)). A release that takes longer than the wait, and any release after a lock at the expiration (Auto-lock set longer than the background time iOS grants), can leave the card data the wallet had loaded, and the photos, recognized text and typed values of an add-card or edit-card flow that was open, in the suspended process's memory until the app runs again. How long the release takes was not measured on a device. The controller that presented an out-of-process picker or the share sheet can outlive the window (above). Files written by a Share still running when `remove()` returns stay in `tmp/Export` until that write ends, or, if iOS suspends the app first, until it runs again. The database itself is locked.
- **Exported files after the app ends without a lock.** Nothing deletes exported files when the app ends while they are on disk: a crash, a force-quit from the app switcher, termination by iOS, or power loss with the share sheet open. They stay in `tmp/Export/<UUID>/` until the next launch, readable whenever the device is unlocked, so a copy of an unlocked device taken without IDWallet being opened, which the [threat model](#threat-model) puts in scope, includes them. Their names carry the card's title. Launch deletes them (`IDWalletApp.init`).
- **Backup exclusion and dead keys, unverified on a device.** Whether `isExcludedFromBackup` holds through an iCloud restore and Quick Start, what a Secure Enclave key restored onto an erased iPhone does, and which errors each case gives are not verified: the simulator has neither backups nor a Secure Enclave. The [Recovery Screen](#recovery-screen) and its Try again are the fallback for a case sorted wrongly.
- **An import that ends half way.** An import that stops between deleting the wallet and moving the copy into place, by a crash, termination or power loss, leaves no wallet; launch deletes the staging folder with the copy in it, and the cards have to be sent again. The user confirmed the replacement first. An error in between does the same, and the screen asks to send again.
- **Transfer key copies.** The transfer key is held in a CryptoKit `SymmetricKey`, and on the receiving iPhone also in the decoded manifest's `Data`, which is released without zeroing, until the import ends or the screen closes. The JSON manifest is zeroed after sealing and after opening.
- **Degraded fallback on device.** The plaintext Factor A fallback is reachable on device whenever `CryptoKit.SecureEnclave.isAvailable` is `false`, not only on the simulator.
- **Security framework buffers.** `SecKeyCreateDecryptedData` returns the plaintext Factor A, and `SecItemCopyMatching` returns Factor B and the degraded Factor A, only as a new `CFData`. The app copies the bytes into a buffer of its own, which it later zeroes, and releases the `CFData` without zeroing; what the freed memory then holds is up to the allocator. The app has no safe way to change this:
  - Its own copy is a separate buffer. Bridging the `CFData` to `Data` copies the bytes, so `FactorA.resetBytes()` and `FactorB.resetBytes()` leave the `CFData` holding the plaintext. Checked on the iOS 26.5 simulator for a Keychain read and for `SecKeyCreateDecryptedData` with a software P-256 key and the app's ECIES algorithm; both return a `__NSCFData`. The Secure Enclave path does not run on the simulator.
  - The `CFData` is immutable. `CFDataGetBytePtr` returns a read-only pointer, and the API does not say how the framework allocated the bytes, so writing through it is not safe.
  - No API writes either value into a buffer the app owns. `SecKeyDecrypt`, the deprecated call that takes an output buffer, accepts only RSA paddings, and in Apple's published Security source (`SecKeyPerformLegacyOperation`) fills that buffer from an intermediate `CFData` that it releases without zeroing. `SecItemCopyMatching` has no such variant.
  - Copies exist before the `CFData` as well. A Keychain value arrives in securityd's XPC reply, which Apple's published client code (`securityd_send_sync_and_do`) releases without zeroing. What CryptoTokenKit, which is not published, keeps from a Secure Enclave decrypt is unknown.

---

## Intentional Debug Behavior

- **DEBUG trace logs the raw-key literal.** This is intentional: it lets a developer open the encrypted database in an external SQLite tool while debugging. In DEBUG builds, the write connection has a profile trace registered before the unlock-time `ATTACH`. The trace logs `expandedDescription`, which GRDB builds from `sqlite3_expanded_sql`, so the bound key literal (and bound values of all other statements, including card data) is passed to `Logger.debug`, or to `print` in previews. Read connections attach before their trace is registered and are not affected. Release builds do not contain the trace. Avoid running DEBUG builds on a device with real cards whose logs may leave the machine, and never ship a build with `DEBUG` defined.
- **DEBUG-only code.** The example cards and the wallet header's ⋯ menu item that adds them, `bootstrapUnlockedDatabase()`, `deleteKeychainDataForPreProductionLaunch()` and the SQL trace exist only in DEBUG builds. `DEBUG` is defined only in the Debug configuration; the scheme's Profile and Archive actions use Release.
- **Simulator-only code.** `SimulatedScanCamera` and every use of it are compiled only for the simulator, so no device build contains it. So are, in DEBUG simulator builds only, the transfer code's Copy Code menu on the receiving screen and the Paste button that stands in for the camera on the sending one, and sending without a passcode where the simulator has none.

In release builds the app logs schema names, Keychain item names, the database paths, the paths of files whose import failed and the paths of export files that failed to write or delete (the paths as private values; an export file's name is the card's title), never card values. GRDB keeps statement arguments out of its errors by default.

---

## Test Coverage

`IDWalletTests` covers:

- **`SensitiveTextFieldTests`**: selected Unicode Copy/Cut, native Cut comparison for legacy and iOS 26 delegate vetoes and editing events, undo/redo, empty selections, chip-backspace behavior and New field draft updates. The helper's absence of `localOnly` is checked by code inspection; these tests do not wait for OS expiry or exercise cross-device Universal Clipboard.
- **`KeyboardExtensionTests`**: the app delegate rejects the keyboard extension point and allows others, and the host app's delegate, installed by the adaptor, is the one that rejects it. Whether iOS then offers only the system keyboard is not checked.
- **`ClipboardLifetimeTests`**: the expiry a copy gets is the stored Clear clipboard time after `date.now`, for each choice, 1 minute with no settings stored, and 30 seconds when the stored time doesn't decode. They check the date the helper computes, not that iOS removes the item.
- **`ScanFileAccessTests`**: memory-backed PDF and image rendering after the original is removed (PDF content is also overwritten first); a 400-page PDF that draws no thumbnail until one is asked for, then draws only that page's, at its size, and keeps it; a thumbnail cancelled before its turn that is never drawn; preservation of originals on valid and invalid imports; and read errors that keep the underlying error. These tests use local files, not a live iCloud or third-party provider.
- **`CardExportTests`**: for a passport, the photo page chosen by default and the chosen pages in the passport's order, two landscape pages to a paper page and a portrait page alone, a pair narrowed to fit US Letter, every page's radius at 16/370 of its width with rounding on, file names with the page only for a page as an image of its own, a long title and page name cut to fit, repeated names numbered after the first in any case, a repeated long page name cut to leave room for its number, control characters replaced and emoji kept whole, Original Size only for pages not combined, and a page that does not decode left out; page and combined-image layout, Original Size pages with the photo alone: sides within 1% of the same proportions on the narrower side's page, the wider photo keeping all its pixels, and other sides and a passport's pages at each photo's size, Original Size offered only while each side gets a page of its own and replaced by the region's page size when the sides are combined, file names (a leading dot, a title cut to fit), separate JPEGs equal to the stored bytes, 8-bit PNGs, square corners on pages and the combined image by default and rounded ones there only with rounding on, at most half the short side of a photo 12 times longer than it is tall, PDF output, the region's page size, the export sheet opening on PDF, Combined, the region's page size and square corners with nothing stored, on the stored format, layout, page size and corners setting after choices are made, and on the region's page size where a stored Original Size is not offered, which stays stored, no export without a front photo or with one that does not decode, and Export offered only when the stored front photo decodes, a back that does not decode left out, files written under `tmp/Export/<UUID>` and deleted when released, the same files written off the caller's actor, a write cancelled before it starts leaving nothing on disk, a cancel after the files are written, through `write`'s `afterWriting` point, deleting them and returning nothing, a `removeAll()` between Share's tap and the start of the write making it write nothing, a `removeAll()` after one side or after both, through the same point, making the write return nothing without the error from the deleted folder, a cancel before a failing write returning nothing instead of the error, a failed write leaving no folder, and `removeAll()` deleting every export with a later release staying quiet. File protection is not checked: the simulator does not report it.

- **`FactorZeroingTests`**: by buffer address, a factor read from the Keychain, the session's Factor A and a decrypted Factor A are each zeroed in the buffer that held them; a key of the wrong length is zeroed before the throw; and a factor stored with `SecItemAdd` or encrypted is zeroed in place afterwards.
- **`RawKeyLiteralTests`**: literal formatting, rejection of non-32-byte keys, and an `ATTACH ... KEY` round trip through SQLCipher with the right and a wrong key. The wrong key throws `wrongKey` and leaves `PRAGMA database_list` on the host connection as it was.
- **`WrongKeyMappingTests`**: `SQLITE_NOTADB` becomes `wrongKey`; other `DatabaseError`s and other errors pass through unchanged.
- **`SQLCipherKeyDerivationTests`**: derivation is refused while locked or locking, and the derived literal equals HKDF-SHA256 over the stored Keychain factors. An unlock that finishes its prompt after a lock has begun leaves the session `.locking`, throws `.locking` and zeroes its Factor A; one that finishes after another unlock keeps the first unlock's Factor A, so the derived key does not change, and zeroes its own. A lock that begins while a derivation reads Factor A waits until the read is over.
- **`FactorADecryptionErrorTests`**: a decryption error with LocalAuthentication's user, system or app cancel, CryptoTokenKit's cancelled by user, or OSStatus `errSecUserCanceled`, becomes `authenticationCancelled` and keeps the error; LocalAuthentication's failed authentication, fallback button, not interactive, biometry locked out, not available or not enrolled, no passcode set and invalid context become `authenticationFailed`, keep the error, and don't mean the keys are unusable; a CryptoTokenKit authentication failure, other OSStatus errors and no error at all become `factorADecryptionFailed`, and so do CryptoTokenKit's communication error (-2) and authentication needed (-9) and OSStatus `errSecUnimplemented` (-4), whose codes are cancel codes in another domain. The errors are made with `CFErrorCreate`, as `SecKeyCreateDecryptedData` returns them. The lock screen's handling of the result is not tested.
- **`UserDatabaseReinstallTests`**: at the production path, as the live app unlocks, a missing database gets every key new, kept for the rest of the launch; a database opened again keeps its keys, and so does a `-wal` left without its database; a database whose path cannot be looked at (`ENOTDIR`) throws and keeps them; a database missing any one key is not unlocked and gets no key made; outside the live app keys are made when any is missing; deleting the keys leaves none and the next unlock makes new ones; deleting the wallet leaves no file and no key; and `UserDatabaseFromBefore17.sqlite`, a database with one card made by the code from before reinstalls got new keys, opens with its keys unchanged and its card readable.
- **`SecureEnclaveKeyReinstallTests`**: with an ordinary Keychain key standing in for the Secure Enclave's (`FactorAKeyStore.ordinaryKeychainKey`), a reinstall replaces the key and Factor A; a database whose key is gone is not unlocked; a key that can't be deleted leaves its replacement a tag of its own; and deleting the keys leaves none.
- **`BackupExclusionTests`**: the databases' folder reads back as excluded from backup.
- **`TransferRequestTests`** and **`TransferPackageTests`**: a code reads back to the same session and key, any other text is not a code, and two sessions differ; a sealed file opens with its session and gives the copy byte for byte; one for another session, a change to any byte of the header, the manifest or the copy, a file cut short or with more after it, a newer format and any other file are refused, and leave no copy behind.
- **`UserDatabaseTransferTests`**: a copy of one wallet replaces another under new keys and opens with the sent cards; a copy says its latest migration and card count; a copy from a newer app, one whose schema differs, one with an extra trigger named `sqlitexhook` or `sqlite_hook` (written into its schema as a crafted file would carry it), one missing a migration and one under another key are refused; the card count asked about is the copy's, not the one the sender sealed; a copy that can't be staged leaves the wallet attached and no staging folder; and the whole way, as the two iPhones take it, a wallet sealed for a code opens and replaces the receiving wallet, one sealed for another code has ended, and one from a newer app asks for an update.
- **`UserDatabaseLockTests`**: unlock and lock on the writer and readers; a failed unlock; a lock whose barrier throws, a lock from a cancelled task, and a read left pending on the write connection; a `DETACH` that fails (a progress handler interrupts that statement alone) leaving the session `.locking`, the writer attached and the connection state detached, until the next lock or unlock detaches it; and `wrongKey` for a new reader and for the standalone pool once Factor B changes.
- **`UserDatabaseAutoLockTests`**: each delay, Immediately and Never; an unreadable or unattached delay; returning before and after the deadline; protected data becoming unavailable; a lock still pending at the expiration; a lock whose `DETACH` fails; the background task lasting until the unlocked window is released, for at most 5 seconds; a lock at the expiration not waiting, and ending a wait under way; and a lock asked for during a wait. These advance a manual clock through `continuousClock`, post to a private `NotificationCenter`, and call the expiration handler's method directly: iOS's own expiration is not exercised.
- **`AppSwitcherCover`** (in `HostedTests`): a deactivation while the session is locked, as the unlock prompt's is, brings up no cover; one after the session is unlocked, with the wallet not presented yet, covers the scene, and so does one with the wallet presented; after a lock whose `DETACH` failed, the cover's own observation of the connection state reads detached, though the write connection is still attached, and a deactivation brings up no cover; the cover goes once the scene activates. The real cover window is put up in the host app's scene, from notifications posted to the test's own `NotificationCenter`.
- **`LockRelease`** (in `HostedTests`): a lock takes the unlocked window down and releases what was shown in it, for each screen the wallet can present, the Settings sheet and a page pushed in it included. The presenter keeps the window it puts up in `WalletPresentation.unlockedWindow`.

`IDWalletSnapshotTests` records the lock screen and the real app-switcher cover in light and dark. These images verify presentation only; they do not verify notification timing, background capture, authentication, or clipboard expiry. Scanner snapshots inject synthetic camera frames, rectangle detections, and edited images instead of starting a camera session or processing photos, and card-details snapshots inject recognized text through `CardDetailsViewController(recognizedTexts:)` instead of running text recognition; production callers omit these inputs and retain real processing.

`IDWalletTests` asserts (`LockRelease`) what a lock does to the unlocked window, with the window put up, locked and taken down by `UnlockedWindowPresenter` hosted in SwiftUI, the way `ContentView` shows it, over a plain hosting controller standing in for the lock screen. It covers nothing open; a card full screen and the delete confirmation from the stack; a card's page alone and with a card full screen or the delete confirmation presented from it; the export sheet with a real share sheet over it, opened by Share, from the stack and from a card's page, both presented without animation; the edit sheet with a scan flow over it, from a card's page; a passport page's scan flow over a card's page; the edit sheet with a new field being typed; the add-card sheet; the scanner's camera, with an injected preview and no capture session; the photo and file pickers, presented from the add-card sheet, over the stack and over a card's page; and the Settings sheet, alone and with a page pushed in it. Each runs with a lock in the foreground and with a removal alone as in the background, except the pickers, which run only with the removal alone: a foreground lock with a picker open takes the window down at once, as the removal alone does. For each, it asserts that a foreground lock leaves the window up below the lock screen when nothing is open and takes it down before `walletRemovalDelay` when anything is, with no `tmp/Export` folder left by then; that from the lock the lock screen's window is key and takes touches and accessibility, and nothing is first responder; that the wallet is released within half the lock animation's length of the removal, and every presented controller and its view within 5 seconds; and that the window is left hidden with no root view controller, the scanner's idle-timer setting is reset, and no `tmp/Export` folder is left, which the export cases check was there before. A lock straight after Share, applied the way SwiftUI's update applies it but before the files are written, leaves no files, and the export screen presents nothing. A lock while a card's page is popped, applied the same way, finds the page already out of the navigation stack and takes the window down at once. A screen counts as able to present a scan only while it is in a window that is shown and has nothing presented over it (`canPresentScan`). A photo handed over to Edit card's start picker, or to the add-card sheet's method screen, while its window is hidden presents no scan flow, and one handed over to a scan flow's own photo or file picker there leaves its screens as they were. Another test asserts the window's levels: below the lock screen until the unlock animation ends, a lock during it cancelling the raise, and an unlock before the removal raising it again. The suite's `continuousClock` wakes from `sleep` at once, without the background-priority yields of swift-clocks' `ImmediateClock`, so the raise waits neither for the unlock animation's 0.55 s nor for those yields. `ExportSharing` asserts that the tray's Export opens the export sheet from the Stack and from a card's page, that a second Share while the files are written or the share sheet is up writes nothing, that closing the export sheet straight after Share, before the writing task has started, leaves no files and opens no share sheet, and that the files outlast an action reported as not completed and go when the share sheet closes.

Snapshot callers can disable the wallet stack's first-appearance animation with `animatesFirstAppearance = false`. This controls only the first appearance's pose transition, or with Reduce Motion on its 0.3 s fade: `isLocked` still poses the stack on the placeholders, and touches and accessibility follow the unlocked window. Production callers retain the default animated first appearance, and every later lock transition still uses the existing animated path. Snapshot databases use the existing DEBUG-only `bootstrapUnlockedDatabase()` with synthetic cards; the presentation controls neither attach `user_db` nor unlock encryption. Full-screen, flip, toast, and delete-sheet snapshots likewise use explicit initial states or non-animated presentation; production call sites retain their defaults.

Each test uses a unique schema name, so its session state, attach path, and Keychain items are isolated from the app's `user_db`, and are removed afterwards. The Keychain-backed suites run only where `DatabaseEncryption.SecureEnclave.isAvailable` is `false` (the simulator), because a Secure Enclave unlock requires a biometric prompt. The Secure Enclave Factor A path is covered only with an ordinary Keychain key standing in for the Secure Enclave's, not with the Secure Enclave itself.
