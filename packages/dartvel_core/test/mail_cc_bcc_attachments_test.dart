// Copies, blind copies, a reply-to address and attachments on a mail message,
// on every provider.
//
// The failures worth a test are the quiet ones: a blind copy written into a
// header every recipient can read (the whole point of Bcc lost, and the list
// of who else got it leaked), a copy that is accepted by the provider and
// never delivered because it went into a field the provider ignores, and an
// attachment that arrives under the wrong name or with its bytes changed.
import 'dart:convert';
import 'dart:typed_data';

import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

import 'smtp_test.dart' show FakeSmtpServer, happyPath;

class _Recorder {
  final List<DVHttpRequest> requests = <DVHttpRequest>[];

  Future<DVHttpResponse> send(DVHttpRequest request) async {
    requests.add(request);
    return const DVHttpResponse(statusCode: 200, body: '{}');
  }

  DVHttpRequest get single {
    expect(requests, hasLength(1));
    return requests.single;
  }

  Map<String, Object?> get json => jsonDecode(utf8.decode(single.body)) as Map<String, Object?>;
}

final Uint8List _pdf = Uint8List.fromList(<int>[0x25, 0x50, 0x44, 0x46, 0x2d, 0x00, 0xff, 0x0a]);

final DVMailMessage message = DVMailMessage(
  from: const DVMailAddress('billing@example.com', name: 'Billing'),
  to: const <DVMailAddress>[DVMailAddress('ada@example.com', name: 'Ada')],
  cc: const <DVMailAddress>[DVMailAddress('finance@example.com', name: 'Finance')],
  bcc: const <DVMailAddress>[DVMailAddress('archive@example.com')],
  replyTo: const DVMailAddress('help@example.com', name: 'Help'),
  subject: 'Your invoice',
  text: 'Attached.',
  attachments: <DVMailAttachment>[
    DVMailAttachment('invoice-42.pdf', _pdf),
  ],
);

void main() {
  group('DVMailAttachment', () {
    test('takes its type from the file name unless given one', () {
      expect(DVMailAttachment('a.pdf', _pdf).contentType, 'application/pdf');
      expect(DVMailAttachment('photo.JPG', _pdf).contentType, 'image/jpeg');
      expect(DVMailAttachment('rows.csv', _pdf).contentType, 'text/csv');
      expect(DVMailAttachment('blob', _pdf).contentType, 'application/octet-stream');
      expect(DVMailAttachment('a.pdf', _pdf, contentType: 'application/x-custom').contentType,
          'application/x-custom');
    });

    test('a name that could end a header line or step out of a folder is refused', () {
      expect(() => DVMailAttachment('a\r\nBcc: x@y.z', _pdf), throwsArgumentError);
      expect(() => DVMailAttachment('a"b.pdf', _pdf), throwsArgumentError);
      expect(() => DVMailAttachment('../etc/passwd', _pdf), throwsArgumentError);
      expect(() => DVMailAttachment('', _pdf), throwsArgumentError);
    });

    test('the bytes are kept as given', () {
      final DVMailAttachment attachment = DVMailAttachment('a.pdf', _pdf);
      expect(attachment.bytes, _pdf);
    });
  });

  test('Resend: cc, bcc and reply_to arrays, attachments base64', () async {
    final _Recorder recorder = _Recorder();
    await ResendMailProvider(apiKey: 'k', transport: recorder.send).send(message);
    expect(recorder.json['cc'], <String>['"Finance" <finance@example.com>']);
    expect(recorder.json['bcc'], <String>['archive@example.com']);
    expect(recorder.json['reply_to'], <String>['"Help" <help@example.com>']);
    expect(recorder.json['attachments'], <Object?>[
      <String, Object?>{'filename': 'invoice-42.pdf', 'content': base64.encode(_pdf)},
    ]);
  });

  test('SendGrid: cc and bcc in the personalization, reply_to, attachments', () async {
    final _Recorder recorder = _Recorder();
    await SendGridMailProvider(apiKey: 'k', transport: recorder.send).send(message);
    final Map<String, Object?> personalization =
        (recorder.json['personalizations']! as List<Object?>).single! as Map<String, Object?>;
    expect(personalization['cc'], <Object?>[
      <String, Object?>{'email': 'finance@example.com', 'name': 'Finance'},
    ]);
    expect(personalization['bcc'], <Object?>[
      <String, Object?>{'email': 'archive@example.com'},
    ]);
    expect(recorder.json['reply_to'], <String, Object?>{'email': 'help@example.com', 'name': 'Help'});
    expect(recorder.json['attachments'], <Object?>[
      <String, Object?>{
        'content': base64.encode(_pdf),
        'filename': 'invoice-42.pdf',
        'type': 'application/pdf',
        'disposition': 'attachment',
      },
    ]);
  });

  test('Postmark: Cc, Bcc and ReplyTo strings, Attachments', () async {
    final _Recorder recorder = _Recorder();
    await PostmarkMailProvider(apiKey: 'k', transport: recorder.send).send(message);
    expect(recorder.json['Cc'], '"Finance" <finance@example.com>');
    expect(recorder.json['Bcc'], 'archive@example.com');
    expect(recorder.json['ReplyTo'], '"Help" <help@example.com>');
    expect(recorder.json['Attachments'], <Object?>[
      <String, Object?>{
        'Name': 'invoice-42.pdf',
        'Content': base64.encode(_pdf),
        'ContentType': 'application/pdf',
      },
    ]);
  });

  test('SES v2: Cc and Bcc in the destination, ReplyToAddresses, Simple attachments', () async {
    final _Recorder recorder = _Recorder();
    await SesMailProvider(
      credentials: const DVAwsCredentials(accessKeyId: 'AKID', secretAccessKey: 'secret'),
      region: 'eu-west-1',
      now: () => DateTime.utc(2026, 12, 24),
      transport: recorder.send,
    ).send(message);
    final Map<String, Object?> destination = recorder.json['Destination']! as Map<String, Object?>;
    expect(destination['CcAddresses'], <String>['"Finance" <finance@example.com>']);
    expect(destination['BccAddresses'], <String>['archive@example.com']);
    expect(recorder.json['ReplyToAddresses'], <String>['"Help" <help@example.com>']);
    final Map<String, Object?> simple =
        (recorder.json['Content']! as Map<String, Object?>)['Simple']! as Map<String, Object?>;
    expect(simple['Attachments'], <Object?>[
      <String, Object?>{
        'FileName': 'invoice-42.pdf',
        'ContentType': 'application/pdf',
        'ContentDisposition': 'ATTACHMENT',
        'RawContent': base64.encode(_pdf),
      },
    ]);
  });

  group('Mailgun', () {
    test('without attachments: cc, bcc and h:Reply-To in the form', () async {
      final _Recorder recorder = _Recorder();
      await MailgunMailProvider(apiKey: 'k', domain: 'mg.example.com', transport: recorder.send)
          .send(DVMailMessage(
        from: message.from,
        to: message.to,
        cc: message.cc,
        bcc: message.bcc,
        replyTo: message.replyTo,
        subject: 'Hi',
        text: 'Hello',
      ));
      final List<String> pairs = utf8.decode(recorder.single.body).split('&');
      expect(pairs, contains('cc=${Uri.encodeQueryComponent('"Finance" <finance@example.com>')}'));
      expect(pairs, contains('bcc=${Uri.encodeQueryComponent('archive@example.com')}'));
      expect(pairs, contains('h%3AReply-To=${Uri.encodeQueryComponent('"Help" <help@example.com>')}'));
    });

    test('with attachments: multipart/form-data carrying the file unchanged', () async {
      final _Recorder recorder = _Recorder();
      await MailgunMailProvider(apiKey: 'k', domain: 'mg.example.com', transport: recorder.send)
          .send(message);
      final String contentType = recorder.single.headers['content-type']!;
      expect(contentType, startsWith('multipart/form-data; boundary='));
      final String boundary = contentType.split('boundary=').last;
      final List<int> body = recorder.single.body;
      final String asLatin1 = latin1.decode(body);
      expect(asLatin1, contains('--$boundary\r\nContent-Disposition: form-data; name="cc"\r\n\r\n'
          '"Finance" <finance@example.com>\r\n'));
      expect(asLatin1, contains('Content-Disposition: form-data; name="attachment"; '
          'filename="invoice-42.pdf"\r\nContent-Type: application/pdf\r\n\r\n'));
      // The file's bytes, including the NUL and 0xFF, are in the body as they are.
      expect(asLatin1, contains(latin1.decode(_pdf)));
      expect(asLatin1.trimRight(), endsWith('--$boundary--'));
    });
  });

  group('SMTP', () {
    test('cc and bcc are recipients; bcc is in no header', () async {
      final FakeSmtpServer server = FakeSmtpServer(happyPath(recipients: 3));
      await SmtpMailProvider(host: 'smtp.example.com', connect: server.connect).send(message);
      expect(server.sentLines, containsAllInOrder(<String>[
        'RCPT TO:<ada@example.com>',
        'RCPT TO:<finance@example.com>',
        'RCPT TO:<archive@example.com>',
      ]));
      final String data = server.sent.substring(server.sent.indexOf('DATA\r\n'));
      expect(data, contains('Cc: "Finance" <finance@example.com>\r\n'));
      expect(data, contains('Reply-To: "Help" <help@example.com>\r\n'));
      expect(data.toLowerCase(), isNot(contains('archive@example.com')));
      expect(data.toLowerCase(), isNot(contains('bcc')));
    });

    test('an attachment makes the message multipart/mixed with the file in base64', () {
      final String raw = DVSmtpClient.buildMessage(
        fromHeader: 'billing@example.com',
        toHeaders: const <String>['ada@example.com'],
        subject: 'Your invoice',
        text: 'Attached.',
        html: '<p>Attached.</p>',
        attachments: <DVMailAttachment>[DVMailAttachment('invoice-42.pdf', _pdf)],
        date: DateTime.utc(2026, 12, 24),
      );
      expect(raw, contains('Content-Type: multipart/mixed; boundary='));
      expect(raw, contains('Content-Type: multipart/alternative; boundary='));
      expect(raw, contains('Content-Type: application/pdf; name="invoice-42.pdf"\r\n'
          'Content-Transfer-Encoding: base64\r\n'
          'Content-Disposition: attachment; filename="invoice-42.pdf"\r\n\r\n'
          '${base64.encode(_pdf)}\r\n'));
      expect(raw, endsWith('\r\n.\r\n'));
    });

    test('a long attachment is wrapped at 76 characters a line', () {
      final Uint8List big = Uint8List.fromList(List<int>.generate(300, (int index) => index % 256));
      final String raw = DVSmtpClient.buildMessage(
        fromHeader: 'billing@example.com',
        toHeaders: const <String>['ada@example.com'],
        subject: 's',
        text: 't',
        attachments: <DVMailAttachment>[DVMailAttachment('data.bin', big)],
        date: DateTime.utc(2026, 12, 24),
      );
      final String encoded = base64.encode(big);
      final String body = raw.split('filename="data.bin"\r\n\r\n')[1].split('\r\n--')[0];
      final List<String> lines = body.trim().split('\r\n');
      expect(lines.every((String line) => line.length <= 76), isTrue);
      expect(lines.join(), encoded);
    });

    test('a message with no attachment is written exactly as before', () {
      final String raw = DVSmtpClient.buildMessage(
        fromHeader: 'billing@example.com',
        toHeaders: const <String>['ada@example.com'],
        subject: 's',
        text: 't',
        date: DateTime.utc(2026, 12, 24),
      );
      expect(raw, isNot(contains('multipart/mixed')));
      expect(raw, contains('Content-Type: text/plain; charset=utf-8'));
    });
  });

  test('the memory provider keeps what was sent, copies and files included', () async {
    final DVMemoryMailProvider memory = DVMemoryMailProvider();
    await memory.send(message);
    expect(memory.sent.single.bcc.single.email, 'archive@example.com');
    expect(memory.sent.single.attachments.single.filename, 'invoice-42.pdf');
  });
}
