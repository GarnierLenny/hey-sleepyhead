# Hey Sleepyhead

You snooze a buzzer. You don't snooze them. Someone you love records your alarm and secretly picks the minute.

- `app/`: the iPhone app (SwiftUI, AlarmKit, iOS 26). Open `app/Sleepyhead.xcodeproj`.
- `server/`: the API (plain Node 24, Postgres). Local: `cd server && npm install && npm run dev` with a `.env` holding `DATABASE_URL`. Port 8787 in the simulator setup.
- Railway builds `Dockerfile` (server only) on pushes that touch `server/`.
