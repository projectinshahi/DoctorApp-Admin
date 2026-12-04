import 'package:admin_drapp/models/admin_test_model.dart';
import 'package:admin_drapp/services/admin_test_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// The checks made before test images are uploaded. The server refuses a
/// whole request when one file in it is too big or the wrong type, so these
/// must catch both before anything is sent.
void main() {
  TestImagePick pick(String name, [int size = 1000]) =>
      TestImagePick(name: name, size: size);

  group('planTestImageUpload', () {
    test('accepts the four allowed types, any capitals', () {
      final plan = planTestImageUpload(
          [pick('a.png'), pick('b.JPG'), pick('c.jpeg'), pick('d.webp'), pick('e.Svg')]);
      expect(plan.accepted.length, 5);
      expect(plan.rejected, isEmpty);
      expect(plan.stopMessage, isNull);
    });

    test('refuses other types and files with no ending', () {
      final plan = planTestImageUpload([pick('scan.gif'), pick('notes.pdf'), pick('ecg1')]);
      expect(plan.accepted, isEmpty);
      expect(plan.rejected.map((r) => r.name), ['scan.gif', 'notes.pdf', 'ecg1']);
      expect(plan.rejected.first.reason, contains('JPG, PNG, WebP or SVG'));
    });

    test('2 MB is allowed, one byte more is not', () {
      final plan = planTestImageUpload([
        pick('ok.png', kTestImageMaxBytes),
        pick('big.png', kTestImageMaxBytes + 1),
        pick('empty.png', 0),
      ]);
      expect(plan.accepted.single.name, 'ok.png');
      expect(plan.rejected[0].reason, contains('2 MB or smaller'));
      expect(plan.rejected[1].reason, contains('empty'));
    });

    test('more than 200 stops the whole upload', () {
      final plan = planTestImageUpload(
          [for (var i = 0; i < kTestImageMaxPerUpload + 1; i++) pick('q$i.png')]);
      expect(plan.stopMessage, contains('at most 200'));
      expect(plan.accepted, isEmpty);
      expect(planTestImageUpload(
              [for (var i = 0; i < kTestImageMaxPerUpload; i++) pick('q$i.png')])
          .accepted
          .length, kTestImageMaxPerUpload);
    });

    test('a name already on the test, or picked twice, is skipped '
        '(the server matches names ignoring capitals)', () {
      final plan = planTestImageUpload(
        [pick('ECG1.png'), pick('ecg2.png'), pick('Ecg2.PNG')],
        existingNames: ['ecg1.PNG'],
      );
      expect(plan.accepted.single.name, 'ecg2.png');
      expect(plan.rejected[0].reason, contains('Already on this test'));
      expect(plan.rejected[1].reason, contains('Picked twice'));
    });
  });

  group('batchTestImages', () {
    test('at most 10 files per request', () {
      final batches =
          batchTestImages([for (var i = 0; i < 23; i++) pick('q$i.png')]);
      expect(batches.map((b) => b.length), [10, 10, 3]);
    });

    test('splits by size, never splitting a file', () {
      const mb = 1024 * 1024;
      final batches = batchTestImages(
          [pick('a.png', 2 * mb), pick('b.png', 2 * mb), pick('c.png', 2 * mb),
           pick('d.png', 2 * mb), pick('e.png', 2 * mb)]);
      expect(batches.map((b) => b.length), [4, 1]);
      expect(batchTestImages(const []), isEmpty);
    });
  });

  group('isMissingTestImageIssue', () {
    TestUploadIssue issue(String field, String message, [String? severity]) =>
        TestUploadIssue(row: 2, field: field, message: message, severity: severity);

    test('a name that matched no uploaded image', () {
      expect(isMissingTestImageIssue(issue('question_image_url',
          '"ecg1.png" is not a URL and no image with that name was uploaded to this test')), isTrue);
      expect(isMissingTestImageIssue(issue('option_a_image_url',
          'No images have been uploaded to this test yet, so "x.png" cannot be resolved. Upload the images first.')), isTrue);
      expect(isMissingTestImageIssue(issue('question_image_url',
          '"x.png" is not a URL ... Imported without an image — add it to question 3 before publishing.',
          'warning')), isTrue);
    });

    test('not for links from another site or non-image columns', () {
      expect(isMissingTestImageIssue(issue('question_image_url',
          'Line 2 uses an image from example.com, which was not uploaded to this test. It will import — check the URL loads.',
          'warning')), isFalse);
      expect(isMissingTestImageIssue(issue('correct_option', 'no image with that name')), isFalse);
    });
  });

  test('TestImage reads both the list and the upload shapes', () {
    final listed = TestImage.fromJson(
        {'id': 4, 'url': 'https://x/a.png', 'originalFilename': 'a.png', 'bytes': 2048});
    final uploaded = TestImage.fromJson(
        {'imageId': 5, 'url': 'https://x/b.png', 'originalFilename': 'b.png'});
    expect(listed.id, 4);
    expect(listed.bytes, 2048);
    expect(uploaded.id, 5);
    expect(uploaded.originalFilename, 'b.png');
  });
}
