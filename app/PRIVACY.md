# Privacy

VITAP Nexus keeps your VTOP data on your phone. The only part that uses a server is the optional
**Friends (social) mode**, which is off until you turn it on.

## Everything except Friends mode

- Your VTOP login, attendance, marks, timetable and exam data stay on your phone. They are fetched
  straight from VTOP and are never sent to a Nexus server.
- No analytics, no ads, no account with us.

## Friends mode (optional)

When you turn it on and create a social account, the app talks to a Supabase database run by the
app's developer.

**What the server stores**
- a random anonymous ID, your chosen username, and your public encryption key
- who is friends with whom, pending requests, and blocks
- your messages, in encrypted form, with who sent them, who received them and when
- reports that people file, including the reason they wrote
- a fingerprint of your recovery code (not the code itself), and a log of recent friend requests so
  the hourly limit works
- Supabase's own technical logs, such as IP addresses and sign-in times

**What the server cannot see**
- the text of your messages: they are encrypted on your phone (X25519 + AES-256-GCM) and only your
  friend's phone can open them
- your private key or recovery code
- your VTOP password, marks, attendance or any other VTOP data
- your real name, email, phone number or registration number: sign-in is anonymous

**What the server can see:** who talks to whom and when. That is true of any chat server.

**Recovery code.** When you create an account you get a recovery code. With it you can restore your
account, friends and chat history on a new phone. If you lose both the phone and the code, the
account cannot be recovered. Anyone who has the code can take over the account, so keep it private.

**Deleting.** "Delete my social account" removes your username, friends, requests and messages from
the server.

**Who runs it.** The developer, who can see the tables above in the Supabase dashboard, protected by
a two-step login. Message text stays unreadable even to them.
