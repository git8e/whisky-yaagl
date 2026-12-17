# Third-Party Notices

## HK4e FPS Unlocker

The frame-rate address resolution used by the Vintner runtime's in-process
FPS unlock worker is derived from
[the original FPS unlock project](https://github.com/34736384/genshin-fps-unlock).

MIT License

Copyright (c) genshin-fps-unlock contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

## MacSideKeyMacro

Parts of the key macro parser, runner, input emitter, and script editor are
adapted from [MacSideKeyMacro](https://github.com/git8e/MacSideKeyMacro).

MIT License

Copyright (c) MacSideKeyMacro contributors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

## Wine and DXMT

Wine and DXMT are runtime downloads, not compiled into this application.
Their provenance, patch requirements and version pinning are documented in
[docs/WINE-CHAIN.md](docs/WINE-CHAIN.md).

- Wine is licensed under the GNU Lesser General Public License v2.1 or later.
  Third-party runtimes are built from [wine-mirror/wine](https://github.com/wine-mirror/wine)
  using the public MacPorts recipes and patch set in
  [riverfog7/macports-wine](https://github.com/riverfog7/macports-wine), and are
  distributed by [yaagl/anime-game-wine](https://github.com/yaagl/anime-game-wine).
  The Vintner runtime is built by this project from WineHQ sources with its own
  documented patch set.
- DXMT is licensed under the MIT License up to and including 0.80, and under the
  GNU Lesser General Public License v2.1 or later from 0.81 onward. Its source is
  [3Shain/dxmt](https://github.com/3Shain/dxmt); signed builds are distributed by
  [dawn-winery/dawn-signed](https://github.com/dawn-winery/dawn-signed). The
  Vintner runtime bundles the upstream 0.81 build.

Corresponding source for the LGPL components is available at the upstream links
above, at the exact revisions recorded in `wine-runtimes.json`.
