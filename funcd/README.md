# funcd-rauthy

rauthy with every user-facing page in funcd's look. The `funcd-ui` branch is an upstream tag
(now `v0.37.2`) plus this series. Of rauthy's server, only the route of the emails' logo is forked.

## What the series changes

- **Design layer**: `frontend/src/css/funcd.css` holds funcd-frontend's tokens (`mantine.theme.ts`:
  primary `#6c5ce7`, primary-tinted neutrals, radius scale; `theme.css`: the page tint) and re-expresses
  every rauthy theme variable in them. That is funcd's look, the default: it outranks the theme CSS that
  rauthy serves on every page whose client has no theme. A client with its own theme
  (`PUT /auth/v1/theme/{client_id}`) shows it on its login page, in light and dark: `app.html` sets
  `data-theme-source="client"` on the body, the theme's variables apply as served, and the funcd
  tokens are derived from them, so the funcd shell takes the client's colors and border radius. A theme
  of rauthy's own client `rauthy`, which funcd-addons' branding without host sets, shows on rauthy's own
  pages (password reset, a new password, registration, account, the logout confirmation, the admin UI);
  a client without a theme of its own keeps funcd's look. rauthy stamps a client without a theme with
  the build time (`ThemeCssFull::find_theme_ts`); that is how the page tells them apart, and the guard
  checks that it still does. Roboto ships self-hosted.
- **Shell**: `frontend/src/lib/funcd/FuncdAuthShell.svelte` draws funcd's header (the mark and the
  wordmark in the text color, as on the docs site; a feature pill for language and theme) and one card.
  On a login page whose client has a logo of its own (`PUT /auth/v1/clients/{id}/logo`), the client's
  logo takes the place of funcd's mark and wordmark; a client without one keeps funcd's. rauthy leaves
  the page's logo timestamp empty for a client without a logo (its logo route would answer with
  rauthy's), so the shell asks for the logo only when the timestamp is set. rauthy's own pages show
  the logo of its own client `rauthy` when it has one, else funcd's: the password reset page knows its
  timestamp, and the others ask for it. `app.html` marks the pages whose logo may not be funcd's, so
  the header stays unseen until it knows which logo it shows. The tab's icon follows that logo, and
  rauthy's own login names its client as the user account, in the page's language.
- **Pages in the shell**: login (`oidc/authorize`), registration, password-reset request, password set /
  activation, e-mail change confirmation, home, logout, device authorization, login revoke, the error
  pages (`lib/Error.svelte`), the OIDC and upstream-provider callbacks, and the account dashboard. The
  dashboard is restyled from its route, so `lib/account` stays upstream's.
- **E-mails**: written in [MJML](https://mjml.io) under `funcd/email/src` and compiled into rauthy's
  askama templates (`templates/email/*.html`, see "Mails" below). The client theme rauthy passes in is
  not used: the values are written out, since mail clients drop CSS variables. The logo is a PNG served
  from the issuer at `<issuer>assets/funcd-email.png`, the one route of rauthy's server that the fork
  changes (`get_funcd_email_logo`, `Logo::email_png`): it answers the logo of rauthy's own pages, rauthy's
  own client's, when it is a raster image, fitted into the emails' 132 × 34 box at twice that size, and
  funcd's lockup otherwise. rauthy keeps an SVG logo as SVG, which mail clients do not show, so a branding
  that wants its logo in the emails gives a PNG or a JPEG. The subject and heading prefix and the sender
  name are config: set `EMAIL_SUB_PREFIX` and `SMTP_FROM`.
- **Back-channel logout for dynamic clients**: upstream refuses `backchannel_logout_uri` on every
  dynamically registered client, so that a registration cannot point rauthy at any address. funcd
  registers its clients dynamically, and its edge takes logout tokens on `/.auth/backchannel-logout`
  (funcd ADR-0377), so a dynamic client may name an http(s) URI with exactly that path and no query
  (`validate_dyn_backchannel_logout_uri` in `src/data/src/entity/clients.rs`); any other is refused,
  as upstream refuses them all. funcd's fence on the engine bounds what rauthy can reach.
- **Left as upstream**: the admin UI (layout kept, colors remapped), the FedCM test page, the backend's
  plain 429 and "blocked" pages, and the admin's custom mails (their own inline HTML).

Each page keeps upstream's instance `<script>` byte-identical; funcd's imports sit in a separate
`<script module>`. Auth logic is forked in one place, the dynamic clients' back-channel logout URI above;
elsewhere a rebase conflicts only on markup.

## The guard

```bash
./funcd/check.sh v0.37.2
```

It fails on a changed file outside the allowlist, on any drift of a page's instance script from the
tag, on an added static asset without `.br`/`.gz` siblings (rauthy serves the precompressed file
to browsers and returns 404 without it), when rauthy no longer stamps a client without a theme
with the build time, which `app.html` relies on, and when the login page's logo timestamp may no
longer be empty for a client without a logo, which the shell relies on.

## Build

The backend builds on Linux only. Node 22 builds the UI, as upstream's `node:22` image does.

```bash
just build-wasm
just build-ui
cargo build --release
```

## Image

`funcd/image/build.sh` builds `ghcr.io/pyvvo/funcd-rauthy:<rauthy version>-funcd.<commit>` the way
upstream's `just build` does: in a builder container (`funcd/image/builder.Dockerfile`) it builds the UI
and the release binaries for amd64 and arm64, then wraps them in upstream's distroless runtime image with
funcd's labels (`funcd/image/Dockerfile`). Run it on a committed tree; it needs a Docker daemon with
enough memory for the release profile's full LTO (a 16 GiB VM is plenty).

```bash
DOCKER="docker --context colima-funcd-build" funcd/image/build.sh
DOCKER="docker --context colima-funcd-build" funcd/image/build.sh --push
```

Without `--push` it loads the build host's platform into Docker. With it, each platform's image is
pushed by digest and `funcd/image/index.sh` tags one index of both; that needs `docker login ghcr.io`
with a token that has `write:packages`. `ARCH=amd64` or `ARCH=arm64` builds one platform only: loading
needs the host's, and a push of one platform leaves the tag to `index.sh` and writes its digest to
`$DIGEST_DIR/<arch>`. The script skips the UI build when the committed frontend sources are unchanged
since the last one, so a rebuild does not relink the binaries.

## Licence

rauthy is licensed under Apache-2.0 (`LICENSE`), which allows this modified version to be published
and distributed. In return, every upstream file the fork changes carries a notice saying so, the image
ships `LICENSE` and `licenses/`, and the name "rauthy" only says where this comes from: funcd-rauthy is
not rauthy's official distribution and is not endorsed by its author. The self-hosted Roboto fonts are
under the SIL Open Font License 1.1 (`funcd/licenses/Roboto-OFL-1.1.txt`). The funcd mark and
wordmark are The funcd Authors'.

## Releases and CI

Releases come from GitHub Actions, as in the other funcd repositories; a local build is only for
development.

- **`funcd-ci.yml`**, on PRs and on `funcd-ui`: the guard (with the mail templates' freshness), the UI
  build, prettier and svelte-check on the fork's frontend files (upstream's own files carry type errors
  at the tag), and upstream's contract tests.
- **`funcd-pr-title.yml`**: PRs are squash-merged with their title as the commit message, so the title
  must be a conventional commit.
- **`funcd-release.yml`**: release-please (`funcd/release-please-config.json`) keeps a release PR open
  on `funcd-ui`. Merging it tags `funcd-rauthy-v<version>`, writes `funcd/CHANGELOG.md`, and runs
  `funcd-image.yml`.
- **`funcd-image.yml`**: builds each platform at the same time on a runner of its own architecture
  (`ubuntu-latest`, `ubuntu-24.04-arm`) with `ARCH=<arch> funcd/image/build.sh --push`, then tags
  `ghcr.io/pyvvo/funcd-rauthy:<version>` with `funcd/image/index.sh`. To try a change to the build
  without a release, run it by hand: `gh workflow run funcd-image.yml -f version=<tag> -f ref=<ref>`.

Release tags carry the `funcd-rauthy-` prefix so they never meet upstream's `v<version>` tags. After a
rebase onto a new upstream tag, the last release commit is no longer in the history: set
`last-release-sha` in the release-please config to the new upstream tag's commit for the next release.

## Develop

The backend runs in a container built from `funcd/dev/Dockerfile`, the UI in vite with hot reload.
The dev config sends mail, and rauthy stops when no SMTP server answers, so mailpit runs beside it.

```bash
docker build -t funcd-rauthy-dev funcd/dev
docker network create rauthy-net
docker run -d --name rauthy-mail --network rauthy-net --network-alias mailpit -p 8025:8025 axllent/mailpit
docker run --rm -v "$PWD":/work -v rauthy-target:/target -e CARGO_TARGET_DIR=/target -w /work funcd-rauthy-dev cargo build
docker run -d --name rauthy-dev --network rauthy-net -p 8080:8080 -e SMTP_URL=mailpit -e SMTP_PORT=1025 \
  -v "$PWD":/work -v rauthy-target:/target -w /work funcd-rauthy-dev /target/debug/rauthy serve
cd frontend && npm ci && npm run dev
```

Open `http://localhost:5173/auth/v1/account`; the dev admin is in `config.toml`, and mailpit shows the
mails at `http://localhost:8025`. Vite proxies
`/auth/v1/dev` by prefix, so `/auth/v1/device` comes from the backend's build: run `just build-ui`
and rebuild the backend to see a change there. Vite serves `app.html` without askama, so it always
shows funcd's look; a client's own theme shows only on the pages the backend serves.

## Mails

Each mail is one MJML document in `funcd/email/src`, with the shared head (fonts, colors, button styles)
and the logo in `src/partials`. `build.mjs` compiles them with MJML in strict mode and without web-font
links, checks that every askama `{{ }}` and `{% %}` survives, and writes `templates/email/<name>.html`.
The generated files are committed, so the backend builds without Node; never edit them by hand.

```bash
cd funcd/email
npm ci
npm run build
```

The logo is `funcd/email/logo.svg` (funcd-frontend's mark and wordmark), rendered at 3x into
`frontend/static/assets/funcd-email.png` (`resvg --zoom 3 funcd/email/logo.svg <png>`). It carries a
thin white halo: in dark mode, Outlook turns the mail's backgrounds grey but never recolors images, so a
plain black logo drops to about 2.8:1 contrast there (checked in Outlook.com on 2026-11-18); on the
light tint the halo does not show.

Fields that can be empty are wrapped in `<mj-raw>{%- if !field.is_empty() -%}</mj-raw>`, so they leave
no gap. The text mails (`*.txt`) and `base.html` stay upstream's; no funcd mail extends `base.html`.
When upstream changes a mail, port the change to its `.mjml` file: the backend build then checks every
field against the Rust struct.

## Checks

```bash
cd frontend
npm run check
node --test tests/password-reset.node.mjs
node --test tests/webauthn-auth.node.mjs
node --test tests/redirect-uri.node.mjs
```

`npm run check` reports 28 errors in upstream files on `v0.37.2` too; the series adds none. The
contract tests need a Chromium: `npx playwright install`, or set `PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH`
to an installed Chrome.

## Rebase on a new upstream tag

```bash
git fetch upstream --tags
git rebase --onto <new-tag> v0.37.2 funcd-ui
./funcd/check.sh <new-tag>
```

Resolve conflicts in the markup only; take upstream's side of every instance script.
