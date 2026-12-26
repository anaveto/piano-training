// Reads a picture of sheet music with homr-rs (src/lib.rs). AGPL-3.0-only, as homr-rs is.
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef struct { const uint8_t *data; size_t length; } PhotoBytes;
typedef struct PhotoScoreReader PhotoScoreReader;

// Five models: segnet, staff_pieces, staff_relations, encoder, decoder. NULL where one is not as expected.
PhotoScoreReader *photo_reader(const PhotoBytes *models, int threads);
void photo_reader_free(PhotoScoreReader *reader);
// The page as MusicXML, or what went wrong with `failed` 1; to be freed with photo_text_free. `bgr`: 3 bytes a pixel, no gaps.
// `progress` is called from several threads with the share that is done, 0 to 1; false ends the reading.
char *photo_read(const PhotoScoreReader *reader, const uint8_t *bgr, size_t width, size_t height, bool (*progress)(void *context, double share), void *context, int *failed);
void photo_text_free(char *text);
