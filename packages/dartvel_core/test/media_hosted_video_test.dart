// A YouTube or Vimeo page link given to DVBox.video plays in the site's own
// player inside the page. These are the links teachers paste.
import 'package:dartvel_core/dartvel.dart';
import 'package:test/test.dart';

void main() {
  group('YouTube', () {
    for (final String link in <String>[
      'https://www.youtube.com/watch?v=AkFi90lZmXA',
      'https://youtube.com/watch?feature=share&v=AkFi90lZmXA',
      'https://m.youtube.com/watch?v=AkFi90lZmXA',
      'https://youtu.be/AkFi90lZmXA',
      'https://www.youtube.com/shorts/AkFi90lZmXA',
      'https://www.youtube.com/embed/AkFi90lZmXA',
      'https://www.youtube-nocookie.com/embed/AkFi90lZmXA',
    ]) {
      test('$link plays from the privacy-enhanced player', () {
        final DVHostedVideo? video = dvHostedVideoOf(link);
        expect(video?.site, DVVideoSite.youtube);
        expect(video?.embedUrl.toString(), 'https://www.youtube-nocookie.com/embed/AkFi90lZmXA?rel=0&playsinline=1');
        expect(video?.pageUrl.toString(), 'https://www.youtube.com/watch?v=AkFi90lZmXA');
      });
    }

    test('a start time carries over in seconds', () {
      expect(dvHostedVideoOf('https://youtu.be/AkFi90lZmXA?t=1m30s')?.embedUrl.queryParameters['start'], '90');
      expect(dvHostedVideoOf('https://www.youtube.com/watch?v=AkFi90lZmXA&t=42')?.embedUrl.queryParameters['start'], '42');
    });
  });

  group('Vimeo', () {
    for (final String link in <String>['https://vimeo.com/76979871', 'https://player.vimeo.com/video/76979871', 'https://vimeo.com/channels/staffpicks/76979871']) {
      test('$link plays from Vimeo\'s player without tracking', () {
        final DVHostedVideo? video = dvHostedVideoOf(link);
        expect(video?.site, DVVideoSite.vimeo);
        expect(video?.embedUrl.toString(), 'https://player.vimeo.com/video/76979871?dnt=1');
        expect(video?.pageUrl.toString(), 'https://vimeo.com/76979871');
      });
    }
  });

  test('a file, another site, or a lookalike host is not a hosted video', () {
    expect(dvHostedVideoOf('https://example.com/lesson.mp4'), isNull);
    expect(dvHostedVideoOf('https://notyoutube.com/watch?v=AkFi90lZmXA'), isNull);
    expect(dvHostedVideoOf('https://www.youtube.com/watch?v=<script>'), isNull);
    expect(dvHostedVideoOf('https://vimeo.com/about'), isNull);
    expect(dvHostedVideoOf('not a url'), isNull);
  });

  test('a source names its hosted video, and only a url source has one', () {
    expect(const DVMediaSource.url('https://youtu.be/AkFi90lZmXA').hostedVideo?.site, DVVideoSite.youtube);
    expect(const DVMediaSource.asset('assets/youtu.be/AkFi90lZmXA').hostedVideo, isNull);
  });
}
