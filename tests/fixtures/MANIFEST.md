# Probe inputs

Fixture_PDFs generates classic cross-reference tables, streams and a one-page document in
memory for each test. Basic contains Helvetica text, a destination, outline, link and AcroForm
widget with no AP. Fixed follows the geometry of the MIT pdflib fixed-appearance regression.
Scan embeds compressed test bytes without changing their encoding. These generators use the
application license. The source probe writes only an exclusively created disposable test file.

The following files are read in place under ../pdflib/tests/fixtures, relative to the app root.
That project's MANIFEST.md records producers, hashes and license details at the revision
in docs/DEPENDENCIES.md. No third-party PDF engine runs during generation or testing.

* encryption/office-calc-aes-256.pdf contains test-only user and owner passwords.
* structure/damaged_encrypted.pdf requires repair and has an empty user password.
* jpx/pillow-gray-53-lrcp.j2k and .oracle.gray supply 60 by 42 grayscale pixels.
* jbig2/generic-arith-template-0.jb2 and .expected supply 44 by 27 packed monochrome pixels.

media/avi_mjpeg_audio_32x16.avi (6000 bytes, SHA-256 d7c0edc1f044ac01f30b7a50ad6660e342f1330a9dd7f9fd7fcf2ba3eee2e9e9)
is copied from ../videolib/tests/fixtures/generated, where videolib's MIT-licensed Videolib_Fixtures
generator (revision 26ecc26) writes it: Motion JPEG 4:2:0 with interleaved PCM sound. The media
checks embed it in generated PDFs; it is never shipped.

The output-profile probe reads a local RGB ICC file up to 16 MiB. It is not bundled.

Session_Checks reads the pdflib encryption/office-calc-plain.pdf, rc4-40, rc4-128,
aes-128 and aes-256 variants and structure/damaged_encrypted.pdf. The test target
uses pdflib's MIT-licensed Testing.Writer and Testing.Encryptor from tests/src/shared
to construct deterministic one-page R5 and unknown-handler fixtures. Only the test
binary links these generators. Disposable scratch files also exercise empty,
irreparable and modified documents. Test-only credentials never enter the CLI.

Mixed generates four cropped pages with negative MediaBox origins, UserUnit
2 and intrinsic rotations 0, 90, 180 and 270. Masked uses the same Pillow
JPEG 2000 fixture listed above with a synthetic one-sample white soft mask.
The constrained decoder case lowers only the image byte budget in a private
test profile.

Run tools/bin/make_fixture from the viewer root to create basic.pdf and
mixed.pdf from Basic and Mixed. The tool refuses to replace differing files.
The development check uses --check, which also refuses missing fixtures.

Navigation_Sample is generated in memory by Fixture_PDFs under the project license.
It has two pages with identical labels, nested direct and named destinations,
an inert JavaScript open action, file and HTTPS links, and a synthetic
password widget. Tests check the descriptors without opening any URL.

Text_Pages and Scripts are generated in memory under the project license.
They exercise WinAnsi, repeated matches, invisible text, accent normalization,
rotated text and ToUnicode mappings for a ligature, Hebrew and vertical CJK.
The mapped font cases follow the pdflib test_search cases cited by the
sibling revision in docs/DEPENDENCIES.md.

## M9 corpus

Corpus_Checks reads all seven reviewed pages from the pdflib test corpus.
It compares 24 dpi viewer tiles to the frozen PGM files using the upstream
mean and outlier limits and checks ordered text and completeness. The PDF
content is MIT licensed. The upstream corpus manifest records the producers,
font subset licenses, independent review and baseline process. The viewer
does not regenerate the baseline or redistribute the corpus. The structure
and fuzz PDFs are MIT pdflib regression inputs. Their file hashes are below.
    fa3b2c1e65676351c2160f95814c6d54e0460bff67b140aac4fde5d0bf715ea8  corpus/book-pdflatex.pdf
    9d728cb23acba1144accd9fcee0139a26a3af482bc7736c3e12139d80e668fa0  corpus/office-calc.pdf
    3dd3ce36ecbc2831bac585a9c6223bf0132bab7e8e8b0f3e9dd493485b6b9d88  corpus/office-writer.pdf
    91bbd3c233b252916febd6844184e76e083af0bb4bf760708dae5dda52a474ae  corpus/scanned-ocr.pdf
    8156c0952c1491bb2e89c9d6c29aa0f1340309375cc4b3266af008bb210c4434  corpus/technical-lualatex.pdf
    1441236d80b645fe0f804884dd720e282fa1a1f9984882c8ac0b6faf28640ec8  corpus/unicode-xelatex.pdf
    1634be4283e0194f93a992f52b1120ce4183d83721cde31dc4ec69295dfc7932  corpus/baselines/book-pdflatex-1.pgm
    4c26a84458c1b207cde0b277576fa53f01fcd6b452bbfaf82b19ea90d48757e7  corpus/baselines/office-calc-1.pgm
    542b61b3a01d2719caca8cc225367c5d47996c4dc5c6cb195b14b9d7f61bdb39  corpus/baselines/office-writer-1.pgm
    a0a3a33f03dc73e37b6193365dcf2355923059161a2a438a3a0a15537ac16204  corpus/baselines/scanned-ocr-1.pgm
    017fcd44ee951f5f3c97295d5ec0f811e60d4d0c5490c6eaf1dcfb4dd55ce99d  corpus/baselines/technical-lualatex-1.pgm
    a459e49fd6f7290be2ff959161b8fcff9281777b42fe0083404fb1ba6586abfe  corpus/baselines/technical-lualatex-2.pgm
    46ad97a1a3a3cdde7d521f09ab1e63d1a61c72e1c85a28420555bd6658b2d1b1  corpus/baselines/unicode-xelatex-1.pgm
    7413dcdfec903be5caf833d6a5e1a9be646313292fad2af8829685c175e8de34  structure/damaged_broken_node.pdf
    c6f5eeee0fd9cf458f946971a3065cd84256b446edf8936201246b0dae03a274  structure/damaged_duplicate.pdf
    6115c6255cbbdf5d25e547c4b6975711c11963ef34d0b463264a3fb39a3829f6  structure/damaged_encrypted.pdf
    272a2bd1866b92151c984f6de12705435c10c4a12955de11732ad6dd8cfb187a  structure/damaged_flate_content.pdf
    bb38f8395ff31c62bf5dde679b03a8ce68976dcb27a05ee8046b292b4d6b3412  structure/damaged_flate_image.pdf
    30952c963c45071090f6f103f662e639f3a09f0967090b2b14e28258082f2f38  structure/damaged_garbage_tail.pdf
    460c0ff85d2f811d5efa5327b02d538497d746fab1b76903dd03b705af159e3f  structure/damaged_junk_absolute.pdf
    7e34046a4a6b3f86b3e81925fd0d155f44b48cf5055d5cbb19b5b09c08f98cae  structure/damaged_junk_relative.pdf
    2590af8f8b0a7d9e2eaf16dc494eac200af83e62e64204e0e76ac2c389f149da  structure/damaged_length_long.pdf
    4824daf4529e537c26c18fda8466fd73578d402ce3aa0d3fdd524c3c0a05c319  structure/damaged_length_short.pdf
    416ce034286608bd6787f91f038ab48b0add3ef1c98f3eb13308a2282740c192  structure/damaged_no_eof.pdf
    c4987b6ca4b951bfd89f9c6f147f5679eb80e9e201d139835e9e84243df4fe83  structure/damaged_object_stream.pdf
    7b143415defac28f5d88194929da50bbcd6fae857bbe1337abda008142cb5bbf  structure/damaged_offsets_shifted.pdf
    88842ebf9466d0325359f14f183723cd9e9fe54add1f4c849385ef41e11c6cf9  structure/damaged_pages_missing.pdf
    42bce9424befd3a77893bba30c8684aef91f49ba5d5f72440e6dba596d9287c9  structure/damaged_startxref_garbage.pdf
    8d046c36e31107567b9eaaca049c01ca1b5a3f19324a85f5b8eb93ae0cde7767  structure/damaged_startxref_missing.pdf
    d7e4a015aa31854e7680a88474f2ff0f3fdfc7b2c3d544808350243c22d9e27f  structure/damaged_truncated.pdf
    0c0659c24617901ae69cf6f90f8634c12b3c24581e488bf70fcdb4bcb2cb9e17  structure/damaged_xref_corrupt.pdf
    4ddb38ce0a96689e8442b1a648da35667ec6fbc74f8e4f05ed4785e78b67ce9e  structure/hybrid.pdf
    a0a54ce0110ff3dcd01e0fc553d75bfafed663c1f2fdfceab24d8707d3886ad0  structure/incremental.pdf
    abcea9ecf15262c2e486dc4cd8a2cbe9ae2635d2530e667870e5b5223b4220fb  structure/linearized.pdf
    5ebcc208dcb517f3ad5b46d8d4df475836d280879b19c0fd62168d6af68074d3  structure/minimal_classic.pdf
    b88c5bb0b985d2587770287a16ad24f92f6bb8f507d36d992c15d8e116f49fd5  structure/object_xref_streams.pdf
    3ca843ae8586a8fed1745a9e3e12d3f212d263aa4774550515d949b3f0117f52  fuzz/seed-1502-1008.pdf
    b2512511714f3ead144249ecb3758b1ca5260c6d4f588afab7ecf11d93b6dfe3  fuzz/seed-1502-242.pdf
    0329120960121f4a9710577ce95a997e37b66d87a48da198c39751bc5e57aca2  fuzz/seed-1502-2972.pdf
    1ad3a1ee10ce07d9da4f4f0aee247bf3c986d3dc3e9e1585f9e27d903ce33342  fuzz/seed-1502-3681.pdf
    30caf8c49f06d3939558d5cd5432a459bda8ecd8e1763fa53d4c90ecd27cccc3  fuzz/seed-1502-4441.pdf
    ab8f4c7dc2fcc081dc97252c1a84e22eabe6113df0b1ba898b512153e3f7e148  fuzz/seed-1502-5338.pdf
    300fee211975847f1ff7b019fdd50c0f7a820e47c3129a2fb101eaf44d752de3  fuzz/seed-1502-5484.pdf
    b7d4291139e13e683b24bb4f3cdbd815159f2a736f878faafa24bcf4dfb8fa4b  fuzz/seed-1502-7570.pdf
    a98dc673bd8e06f2048104482d1950a4b97ab80115577b566a4f5c1a501f1990  fuzz/seed-1502-8622.pdf
    88606af42ccb5da0914ff17ac40b49857fcb69964dc7309919207828ca92ab45  fuzz/seed-1502-9225.pdf
    4ef982775d7aa2d15bbad2fc5b6899bfb0f7677e5286b45ae35a4cb99acfff32  fuzz/seed-1502-9471.pdf
