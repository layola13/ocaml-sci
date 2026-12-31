/* png link shim (rust2rattle third-party link route,
 * 2026-12-31): the single C point where the png shim
 * leaves Rattle.  Everything else (chunk layout, row
 * filters, CRC) stays in shims/png.rt; only the DEFLATE
 * body is foreign, linked from the system zlib.
 *
 * Why zlib and not libpng: the non-equivalent piece of
 * the old hand-written shim was exactly the DEFLATE
 * body (stored blocks).  libpng would take over chunk
 * ordering, sRGB/cICP passthrough and the writer
 * abstraction as well, for no byte-equivalence gain --
 * neither libpng nor zlib reproduces the png crate's
 * fdeflate (Compression::Fast) byte stream.  See
 * docs/rust2rattle-thirdparty-link.md.
 *
 * Contract: r2r_png_zlib_deflate writes a complete zlib
 * stream (RFC 1950 wrapper around DEFLATE) for in[0..in_len)
 * into out[0..out_cap) at the given level (the .rt side
 * passes 1, Z_BEST_SPEED, the fast-compression analog of
 * png's Compression::Fast) and returns the byte count.
 * On any failure it returns a negative code and writes
 * nothing the caller may use; the .rt side turns that
 * into a loud EncodingError.  There is deliberately no
 * stored-block fallback: a silent downgrade would fake
 * success with a different byte shape.
 *
 * Build: cc -O2 -o image imports.o png_zlib_shim.c -lz
 * (assemble.sh does this; missing cc/zlib fails loudly).
 */
#include <zlib.h>

long r2r_png_zlib_deflate(const unsigned char *in, long in_len,
                          unsigned char *out, long out_cap,
                          long level) {
    if (in == 0 || out == 0 || in_len < 0 || out_cap <= 0) {
        return -1;
    }
    if (level < 0 || level > 9) {
        return -2;
    }
    z_stream strm;
    strm.zalloc = Z_NULL;
    strm.zfree = Z_NULL;
    strm.opaque = Z_NULL;
    strm.next_in = (Bytef *)in;
    strm.avail_in = (uInt)in_len;
    strm.next_out = out;
    strm.avail_out = (uInt)out_cap;
    if (deflateInit(&strm, (int)level) != Z_OK) {
        return -3;
    }
    int rc = deflate(&strm, Z_FINISH);
    long produced = (long)strm.total_out;
    int end_rc = deflateEnd(&strm);
    if (rc != Z_STREAM_END) {
        /* Includes Z_BUF_ERROR when out_cap was too small:
         * loud failure, never a truncated stream. */
        return -4;
    }
    if (end_rc != Z_OK) {
        return -5;
    }
    return produced;
}
