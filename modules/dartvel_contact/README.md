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

## Checks and spam

- **Rules.** Name, email (100 / 254 characters), an optional subject (150)
  and the message (5000), in the framework's `DVRule` vocabulary. The form,
  `contactSend` and the `ContactMessage` data model hold a message to the
  same rules, so a record written from Studio is checked too.
- **Rate limit.** Five messages an hour from one address.
- **Spam protection is the framework's.** `contactSend` requires the signed
  form proof of every caller (a stamp of when the form was drawn, a hidden
  field, and the captcha you configure in `dartvel.forms`), so a script
  posting straight to the API is refused. The module adds nothing of its own.

## Without JavaScript

The page the server sends is a real form posting to `contactSend`, so a
message can be sent before the app loads or with scripting off. The same
checks run: the rules, the rate limit and the form proof, which the server
writes into the form it draws. A refused send shows the form again with
what was typed and each problem next to its field; an accepted one goes on
to the thank-you page at `/contact/sent` (under wherever the module is
mounted). A message sent with the app lands on that page too, so both
ways of sending end at the same address. The page is the one the build
captured, in the app's look, with its fields made the form; the app takes
over in place. With scripting off the fields and the button keep the
app's fill, border, corners and colours, light and dark.

## Settings

| Setting | Default |
|---|---|
| Send new messages to | empty (kept in Studio only) |
| Heading | `Get in touch` |
| Text under the heading | empty |
| What the sender sees after sending | `Thank you. Your message has been sent.` |

## Not yet

- No form designer: the fields are name, email, subject and message.
- Studio's Data screen is the inbox; there is no unread count on the menu yet.
