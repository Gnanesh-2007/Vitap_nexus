# Privacy

VITAP Nexus keeps your VTOP data on your phone. The only part that uses a server is the optional
**Friends (social) mode**, which is off until you turn it on.

## Everything except Friends mode

- Your VTOP login, attendance, marks, timetable and exam data stay on your phone. They are fetched
  straight from VTOP and are never sent to a Nexus server.
- No analytics, no ads, no account with us.
- A picture of your ID card, if you add one behind your student pass, is kept only inside the app on
  your phone and is never uploaded.

## Friends mode (optional)

When you turn it on and create a social account, the app talks to a Supabase database run by the
app's developer.

**What the server stores**
- a random anonymous ID, your chosen username, and your public encryption key
- who is friends with whom, pending requests, and blocks
- your messages, in encrypted form, with who sent them, who received them and when, and whether
  they were read
- photos you send, in encrypted form, until they expire or you delete them
- the hours you share with a friend, encrypted the same way as chat, so the server only holds
  scrambled bytes (and the app only ever puts class hours in them, never subject names or rooms)
- reports that people file, including the reason they wrote
- a fingerprint of your recovery code (not the code itself), and a log of recent friend requests so
  the hourly limit works
- a push token for your phone, so alerts can reach it
- Supabase's own technical logs, such as IP addresses and sign-in times

**What the server cannot see**
- the text of your messages, replies, reactions and photos: they are encrypted on your phone
  (X25519 + AES-256-GCM) and only your friend's phone can open them
- your private key or recovery code
- your VTOP password, marks, attendance, timetable or any other VTOP data
- your real name, email, phone number or registration number: sign-in is anonymous

**What the server can see:** who talks to whom and when, how big a message or photo is, and when a
message was read. That is true of any chat server.

**Message alerts.** To notify you of a new message, the server sends a push through Google's
Firebase Cloud Messaging. That alert carries the sender's username and the message ID, never the
message text or photo. Google can see that a notification was delivered to your phone. Your phone
decides what to show.

**Typing and read signals.** These travel over a live channel that only you and your friend can
join. They are not stored.

**Photos.** Photos are resized and encrypted on your phone before upload. They expire after 30
days and are removed from the server and from your phone. A friend can still save a photo to their
own gallery or screenshot it, and nothing in the app can prevent that.

**Delete for everyone.** Removes a message you sent from the server and from your friend's chat. It
cannot erase a screenshot or a copy your friend already made.

**Key changes.** The app remembers each friend's encryption key. If it ever changes, the app warns
you before you keep chatting, so you can check with them in person.

**Recovery code.** When you create an account you get a recovery code. With it you can restore your
account, friends and chat history on a new phone. If you lose both the phone and the code, the
account cannot be recovered. Anyone who has the code can take over the account, so keep it private.
Because the code can rebuild your keys, old messages stay readable to whoever holds it; there is no
forward secrecy.

**Keep-alive.** A scheduled request pings the server now and then so the free hosting plan does
not pause it. It carries no user data.

**Deleting.** "Delete my social account" removes your username, friends, requests, messages and
photos from the server.

**Who runs it.** The developer, who can see the tables above in the Supabase dashboard, protected by
a two-step login. Message text and photos stay unreadable even to them.