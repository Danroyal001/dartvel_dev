import 'package:material_ui/material_ui.dart';

import '../components/site.dart';
import '../dartvel_client/dartvel_client.dart';

@DVPage(
  title: 'Terms of use',
  description:
      'The terms for using dartvel.dev, Dartvel Studio on it, and '
      'the Dartvel software, from SigmaDev Digital.',
  showAppBar: false,
  sitemap: DVPageSitemap(
    priority: 0.3,
    changeFrequency: DVSitemapChangeFrequency.yearly,
  ),
)
@pragma('vm:entry-point')
Widget _termsPage(BuildContext context) => const SiteScroll(<Widget>[
  Section(
    grain: true,
    children: <Widget>[
      Eyebrow('TERMS OF USE'),
      Heading('The terms for dartvel.dev and Dartvel.', level: 1),
      Body('Last updated 30 December 2026.'),
      Body(
        'Dartvel and dartvel.dev are made by SigmaDev Digital. Contact us at '
        'info@sigmadev.digital. By using the site you agree to these terms.',
      ),
      ExternalLink('Registration details', kRegistrationUrl),
    ],
  ),
  Section(
    tint: true,
    children: <Widget>[
      Eyebrow('THE SOFTWARE'),
      Heading('Its licence decides what you can do with Dartvel.'),
      Body(
        'The Dartvel framework, CLI and packages are published under '
        'the FSL-1.1-MIT licence, which you can read in each package and '
        'in the repository. That licence sets what you '
        'may do with the code. Apps you build with Dartvel are yours.',
      ),
      Body(
        'Dartvel is provided as it is, as the licence says. We work to '
        'keep it correct and secure, but you are responsible for testing '
        'what you build with it before you rely on it.',
      ),
    ],
  ),
  Section(
    children: <Widget>[
      Eyebrow('THIS WEBSITE'),
      Heading('Using dartvel.dev.'),
      Body(
        'The documentation and examples are there to help you build with '
        'Dartvel. Code samples on the site may be used in your own '
        'projects.',
      ),
      Body(
        'The site\'s name, logo, design and text belong to SigmaDev '
        'Digital, except where they are credited to someone else.',
      ),
      Body(
        'Do not attack or overload the site, try to get into accounts '
        'that are not yours, scrape it in bulk, or use it to send spam. '
        'We may block access that does.',
      ),
      Body(
        'Studio access on dartvel.dev is given by invitation. Keep your '
        'sign-in details private; you are responsible for what is done '
        'with your account.',
      ),
    ],
  ),
  Section(
    tint: true,
    children: <Widget>[
      Eyebrow('DARTVEL CLOUD'),
      Heading('Buying and using Dartvel Cloud.'),
      Body(
        'Sign-up and hosting on Dartvel Cloud are open. Plans are paid for in '
        'advance, for 1, 3, 6 or 12 months, at the prices on the Cloud page. '
        'There is no free tier, and a plan does not renew by itself. Naira '
        'prices are before VAT: 7.5% VAT is added when you pay in naira.',
      ),
      Body(
        'Every limit of a plan is firm. At a limit builds wait or the app '
        'pauses until next month or a bigger plan, and nothing is billed '
        'afterwards.',
      ),
      Body(
        'Studio Pro is built and comes with Dartvel Cloud plans, but Cloud does not offer it yet.',
      ),
    ],
  ),
  Section(
    children: <Widget>[
      Eyebrow('CANCELLING AND REFUNDS'),
      Heading('How to cancel a Cloud plan or get a refund.'),
      Body(
        'You can cancel any time. Your plan stays active until the end of '
        'the last month you paid for, then it stops. We make no further '
        'charges.',
      ),
      Body('We do not refund part of a month.'),
      Body(
        'If you paid for several months ahead, we don\'t refund the months '
        'you haven\'t used yet, unless the charge was a mistake.',
      ),
      Body(
        'If we charged you by mistake, such as a double charge, a charge '
        'after you cancelled, or the wrong amount, tell us within 14 days '
        'and we refund it in full.',
      ),
      Body(
        'To cancel, email info@sigmadev.digital from the address on your '
        'account. A plan does not renew by itself, so you are not charged '
        'again unless you pay again. To close your account yourself, sign '
        'in to Dartvel Cloud, open Settings and choose Delete my account. '
        'That takes your hosted apps offline at once.',
      ),
      Body(
        'To ask for a refund, email info@sigmadev.digital with the date and '
        'amount of the charge. The money goes back the way you paid. Our '
        'payment provider, Flutterwave, says a card refund takes 3 to 15 '
        'business days to show up, and a bank transfer refund takes 24 to '
        '48 business hours.',
      ),
    ],
  ),
  Section(
    tint: true,
    children: <Widget>[
      Eyebrow('LIABILITY AND LAW'),
      Heading('The usual limits, stated plainly.'),
      Body(
        'We work to keep the site available and accurate, but we cannot '
        'promise it will always be online or free of errors. To the '
        'extent the law allows, we are not liable for indirect losses '
        'from using the site or the software. Nothing here limits rights '
        'you have under consumer protection law.',
      ),
      Body(
        'These terms are governed by the laws of the Federal Republic '
        'of Nigeria. We may update them; the version on this page, with '
        'the date at the top, is the one that applies.',
      ),
    ],
  ),
]);
