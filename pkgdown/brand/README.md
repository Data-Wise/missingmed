# missingmed artwork

The Yazd series uses an incomplete mosaic (معرق) for missingmed: one displaced
piece makes the missing element visible. `missingmed.svg` is the Inside
variant, centered on a transparent square. Its lettering is outlined, so
exports do not depend on installed fonts.

`pkgdown/favicon/favicon.svg` is the same mark without the lettering, with
the mosaic centered and enlarged. Keep the manifest paths relative so the icons
also load from a subdirectory.

From the repository root, use librsvg and ImageMagick to export the assets.

```sh
rsvg-convert pkgdown/brand/missingmed.svg > man/figures/logo.png
(
  cd pkgdown/favicon || exit 1
  rsvg-convert -w 96 favicon.svg > favicon-96x96.png
  rsvg-convert -w 180 favicon.svg > apple-touch-icon.png
  rsvg-convert -w 192 favicon.svg > web-app-manifest-192x192.png
  rsvg-convert -w 512 favicon.svg > web-app-manifest-512x512.png
  magick web-app-manifest-512x512.png \
    -define icon:auto-resize=64,48,32,16 favicon.ico
)
```
