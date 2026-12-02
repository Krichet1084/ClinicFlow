# ClinicFlow – Virtual Waiting Room (Flutter + Firestore)

GNG1103 · Group 4 (FTF)

One app, two experiences, chosen by the account you sign in with:

- **Patient account:** check in with the clinic's QR code, see your place in line and wait live,
  get "Almost your turn" and "It's your turn" alerts, find Ottawa clinics on a map, book and
  cancel appointments.
- **Staff account:** the clinic dashboard. Call the next patient, start and complete visits,
  no-shows, priority, walk-ins, settings, the check-in QR code and upcoming appointments.

Everything is written in Dart. The backend is Firebase Authentication + Cloud Firestore on the
**free Spark plan**: no Cloud Functions, no Node.js, no credit card. Patients and staff use their
own devices and share the same live queue.

---

## 1. Install

- **Flutter** 3.24 or newer: https://docs.flutter.dev/get-started/install
- **Google Chrome**

## 2. Create the free Firebase project (about 10 minutes, once)

1. Go to https://console.firebase.google.com → **Create a project** (Analytics not needed).
2. **Build → Authentication → Get started → Email/Password → Enable → Save.**
3. **Build → Firestore Database → Create database.** Location: `northamerica-northeast1 (Montréal)`
   so data stays in Canada. Start in **production mode**.
4. In Firestore, open the **Rules** tab, delete what's there, paste the whole of `firestore.rules`
   from this folder, and click **Publish**.
5. **Project settings (gear icon) → Your apps → Web (`</>`)**. Name it `clinicflow`, register it,
   and copy the values from the `firebaseConfig` it shows.
6. Open `lib/firebase_options.dart` and put those values in the `web` section
   (`apiKey`, `appId`, `messagingSenderId`, `projectId`, `authDomain`). Use the same
   `projectId` in the `android` and `ios` sections too.

   > Prefer the command line? `dart pub global activate flutterfire_cli` then
   > `flutterfire configure` fills this file for every platform (needs the Firebase CLI).

## 3. Set up the Flutter project (once)

From inside the `clinic_flow` folder:

```bash
flutter create . --project-name clinic_flow --platforms web,android,ios
rm test/widget_test.dart          # Windows: del test\widget_test.dart
flutter pub get
```

## 4. Run it

```bash
flutter run -d chrome
```

## 5. First-time accounts

**Staff (once per clinic):**

1. In the app, choose **Create account** and sign up with your staff email. Every new account
   starts as a patient.
2. In the Firebase console, open **Firestore → users →** your account's document and change
   `role` to `staff`. Then **Add field** `clinicId` (string) = `riverside`.
3. Back in the app, refresh. You'll see **Set up your clinic**. Keep the code `QUEUE7` (or type
   your own) and tap **Set up clinic**. This creates the clinic, its check-in code, the 12 sample
   Ottawa clinics on the map and three sample bookings.

**Patients:** create an account in the app on any device. That's all.

## 6. Use it on phones and other computers

Run `flutter build web`. That creates the folder `build/web`, which you can put online for free:

- **Netlify:** drag the `build/web` folder onto https://app.netlify.com/drop, then rename the
  site (e.g. `clinicflow`) under Site configuration.
- **Firebase Hosting:** `firebase deploy --only hosting` (needs the Firebase CLI).

Then, in the Firebase console, go to **Authentication → Settings → Authorized domains** and add
your site's domain (e.g. `clinicflow.netlify.app`), or sign-in will be blocked there.

Staff open the site on the front-desk computer, and patients open it on their phones. Each signs in
with their own account.

## 7. Demo script

1. **Staff** signs in on a laptop, which opens the dashboard. Show the check-in QR code from the
   QR button.
2. **Patient** signs in on a phone → **Check in** → scan the QR code (or enter `QUEUE7`). They
   appear on the dashboard immediately.
3. Staff press **Call next patient**. The patient's place in line and wait update live. At number 2,
   the patient gets **Almost your turn**; when called, **It's your turn**. Tapping **I'm on my way**
   shows "On the way" on the dashboard.
4. Patient opens **Clinics** → picks a clinic on the map → **Book appointment** → reason, day,
   time. It appears in **My visits**, and for Riverside also on the staff dashboard.
5. Staff cancel a booking: the patient sees "Cancelled by the clinic".

## 8. How it works

```
Patient app ──┐                         ┌── Staff dashboard
              │   Cloud Firestore        │   (also keeps everyone's place
              └──►  users/               ◄──┘    in line up to date)
                    clinics/{id}            settings, live wait summary
                    clinics/{id}/queue/     one doc per check-in
                    checkinCodes/{code}     proves you're at the front desk
                    directory/{id}          clinics on the map
                    appointments/{id}       bookings
                    bookedSlots/{id}        one per booked time (no double-booking)
```

- **Security (`firestore.rules`):** patients can only check themselves in, with the clinic's
  current code, while check-in is open. They can only read their own entry and bookings, and can
  only acknowledge or leave. Only staff of that clinic can call, start, complete or reorder
  patients. Staff access is granted only from the Firebase console.
- **Queue updates:** the staff dashboard recalculates every waiting patient's position and
  estimate whenever the queue changes, and writes them for patients to see. Keep the dashboard
  open while the clinic is running.
- **Wait estimate:** people ahead × average visit length ÷ doctors on duty. The average is a
  rolling average of the last 10 completed visits, shown to patients as a range.
- **Alerts** appear while the patient has ClinicFlow open (a tab or the app). There are no
  notifications when it is closed. A production version would add Cloud Functions + Firebase
  Cloud Messaging for that.
- **Map:** OpenStreetMap tiles via `flutter_map`. Clinic names are sample data in real Ottawa
  neighbourhoods. Replace `lib/data/sample_clinics.dart` with real clinics before public use.

```
lib/
  main.dart, app.dart, config.dart, firebase_options.dart
  models/models.dart              queue entries, clinics, directory, appointments
  services/api.dart               every Firestore read and write
  services/queue_logic.dart       queue rules, tickets, dates and slots (unit-tested)
  services/auth_service.dart      sign in / register / sign out
  data/sample_clinics.dart        the Ottawa clinic directory used by setup
  screens/auth_gate.dart          sends each account to its own interface
  screens/patient/                check-in, scanner, live queue, alerts, clinics map, booking, visits
  screens/staff/                  dashboard, setup, appointments, dialogs, QR code
test/logic_test.dart              flutter test
firestore.rules                   security rules (paste into the console)
```

**Tests:** `flutter test`

## 9. Local emulators instead of a real project (optional)

If you'd rather not create a Firebase project, the app uses local emulators automatically while
`lib/firebase_options.dart` still holds the placeholder `demo-clinicflow` project. This needs the
Firebase CLI (`npm install -g firebase-tools`) and Java 21:

```bash
firebase emulators:start          # Auth + Firestore, UI at http://localhost:4000
flutter run -d chrome
```

Make your staff account in the Emulator UI (Firestore tab) the same way as step 5. Emulator data is
cleared when the emulators stop.

## 10. Troubleshooting

- **"That isn't allowed for this account":** the rules weren't published (step 2.4), or a staff
  account is missing `role: staff` / `clinicId`.
- **Stuck on "Working out your place…":** no staff dashboard is open. Open it, and positions
  update right away.
- **Map tiles don't show on Android:** add
  `<uses-permission android:name="android.permission.INTERNET"/>` to
  `android/app/src/main/AndroidManifest.xml`.
- **Sign-in fails on your hosted site:** add its domain to Authorized domains (step 6).
- **`flutter pub get` version conflict:** `flutter pub upgrade --major-versions`.
- **Want patients on phones only (test plan rule):** run with
  `--dart-define=PATIENTS_MOBILE_ONLY=true`.
