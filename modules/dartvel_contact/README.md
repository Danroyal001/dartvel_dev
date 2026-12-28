# dartvel_contact

A contact form for any Dartvel app. Messages are checked on the server, kept
in Studio first, then mailed to you. The page is server-rendered first and
taken over by the app in place, in the app's own theme (light and dark).

```sh
dartvel add contact
```

That adds the package and mounts the form at `/contact`:

```yaml
dartvel:
  modules:
    contact:
      package: dartvel_contact
      mount: /contact
```

## Your inbox

Every message is a `ContactMessage` record: Studio → **Data → ContactMessage**.
Each one has the sender's name, email, subject, message, the time it arrived
and a status (`unread`, `read`, `answered`, `archived`) you change there. Only
your team can read them; the form sends and never reads back.

A message holds only what the person typed and when. Their email is the
record's privacy subject, so an access or erasure request finds it, and a
message is erased two years after it arrived.

## Mail

Set **Send new messages to** in Studio → **Modules → Contact form**. Each new
message is mailed there from your app's sender, with **Reply-To** set to the
person who wrote, so replying answers them.

The app needs a mail provider and a sender, the same ones its account mails
use:

```dart
DV.Notifications.mail.useProvider(SmtpMailProvider(/* ... */));
DV.Notifications.useMailSender(const DVMailAddress('hello@example.com', name: 'Example'));
```

The message is saved before the mail is tried. With no address, no provider,
or a provider that is down, it is still in Studio, and the server log says why
it was not mailed.

## Spam

- **Trap field.** A field no person sees; anything in it is a bot.
- **Fill time.** A form sent sooner than three seconds after it was shown is
  refused. A script posting straight to the server sends no time at all.
- **Rate limit.** Five messages an hour from one address.
- **A challenge, if you have one.** Set `contactBotProtection` to a
  `DVBotProtection` (Turnstile, hCaptcha or your own) on the server and its
  token is checked too.

A refused submission is told only "That did not go through. Wait a moment,
then try again."; the reason goes to the server log.

## Settings

| Setting | Default |
|---|---|
| Send new messages to | empty (kept in Studio only) |
| Heading | `Get in touch` |
| Text under the heading | empty |
| What the sender sees after sending | `Thank you. Your message has been sent.` |

## Not yet

- The framework-wide form protection (signed stamps, bundled captcha widgets)
  is in review; once it is in, the form uses it and the challenge needs no code.
- No form designer: the fields are name, email, subject and message.
- Studio's Data screen is the inbox; there is no unread count on the menu yet.
