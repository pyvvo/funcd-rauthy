#!/usr/bin/env bash
# funcd fork guard. Run in CI on the funcd-ui branch, against the upstream tag
# the branch is rebased on:   funcd/check.sh v0.37.2
#
# 1. The branch only touches the funcd allowlist (styles, assets, the funcd
#    component folder, the markup of the user-facing auth pages, and the route
#    of the emails' logo in rauthy's server).
# 2. The instance <script> of every rewritten page is byte-identical to
#    upstream: auth logic (CSRF, PoW, WebAuthn, redirects) is never forked.
# 3. Every static asset we add ships .br/.gz siblings: rauthy's asset handler
#    serves `<path>.br` / `<path>.gz` to browsers and 404s without them.
# 4. The mail templates are what funcd/email/src compiles to (MJML); SKIP when
#    funcd/email has no node_modules (run `npm ci` there).
# 5. rauthy still stamps a client without a theme of its own with the build
#    time: app.html compares the page's theme_ts with it to tell a client's own
#    theme from rauthy's default.
# 6. rauthy still leaves the login page's tpl_client_logo_updated empty for a
#    client without a logo of its own (the logo route falls back to rauthy's):
#    the header shows a client's logo in place of funcd's only when it is set.
set -euo pipefail

UPSTREAM="${1:?usage: funcd/check.sh <upstream-tag>}"

pages=(
    'frontend/src/routes/+page.svelte'
    'frontend/src/routes/account/+page.svelte'
    'frontend/src/routes/device/+page.svelte'
    'frontend/src/routes/oidc/authorize/+page.svelte'
    'frontend/src/routes/oidc/callback/+page.svelte'
    'frontend/src/routes/oidc/logout/+page.svelte'
    'frontend/src/routes/providers/callback/+page.svelte'
    'frontend/src/routes/users/register/+page.svelte'
    'frontend/src/routes/users/password_reset/+page.svelte'
    'frontend/src/routes/users/{id}/reset/reset/+page.svelte'
    'frontend/src/routes/users/{id}/email_confirm/email_confirm/+page.svelte'
    'frontend/src/routes/users/{id}/revoke/revoke/+page.svelte'
    'frontend/src/lib/Error.svelte'
)

allow='^(funcd/.*'
allow+='|\.github/workflows/funcd-[a-z-]+\.yml'
allow+='|frontend/svelte\.config\.js'
allow+='|src/api/src/html\.rs|src/bin/src/server\.rs|src/data/src/entity/(logos|clients)\.rs'
allow+='|frontend/src/app\.html'
allow+='|frontend/src/css/(funcd|global)\.css'
allow+='|frontend/src/lib/funcd/.*'
allow+='|frontend/src/lib/Error\.svelte'
allow+='|frontend/static/assets/(fonts/.*|favicon\.svg|funcd-email\.png|rauthy_(dark|light)\.svg)'
allow+='|templates/email/(change_info|confirm_change|email_registered_already|event|login_location|otp'
allow+='|reset|reset_info)\.html'
allow+='|frontend/src/routes/(account/|device/|oidc/authorize/|oidc/callback/|oidc/logout/'
allow+='|providers/callback/|users/register/|users/password_reset/|users/\{id\}/reset/reset/'
allow+='|users/\{id\}/email_confirm/email_confirm/|users/\{id\}/revoke/revoke/)?\+page\.svelte'
allow+=')$'

fail=0

outside=$(git diff --name-only "$UPSTREAM"...HEAD | grep -Ev "$allow" || true)
if [ -n "$outside" ]; then
    echo "files outside the funcd allowlist:"
    echo "$outside" | sed 's/^/  /'
    fail=1
fi

instance_script() {
    awk '/^<script lang="ts">/{s=1} s; /^<\/script>/{if (s) exit}'
}

for p in "${pages[@]}"; do
    a=$(git show "$UPSTREAM:$p" | instance_script | sha256sum)
    b=$(instance_script < "$p" | sha256sum)
    if [ "$a" != "$b" ]; then
        echo "instance script differs from upstream: $p"
        fail=1
    fi
done

while IFS= read -r f; do
    case "$f" in
        *.png | *.webp | *.jpg | *.br | *.gz) continue ;;
    esac
    if [ ! -f "$f.br" ] || [ ! -f "$f.gz" ]; then
        echo "missing precompressed variant (.br/.gz) for $f"
        fail=1
    fi
done < <(git diff --name-only --diff-filter=A "$UPSTREAM"...HEAD -- frontend/static/assets)

theme=src/data/src/entity/theme.rs
if ! grep -qF 'last_update: BUILD_TIME.timestamp(),' "$theme" ||
    ! grep -qF 'Ok(Self::find_with_default(client_id).await?.last_update)' "$theme"; then
    echo "$theme no longer gives a client without a theme the build time: see frontend/src/app.html"
    fail=1
fi

if ! grep -qF 'let logo_updated = Logo::find_updated(&client.id, &LogoType::Client).await?;' src/api/src/oidc.rs ||
    ! grep -qF '"SELECT updated FROM client_logos WHERE client_id = $1 AND (res = $2 OR res = $3)"' \
        src/data/src/entity/logos.rs ||
    ! grep -qF 'Self::ClientLogoUpdated(i) => i.map(|i| i.to_string()).unwrap_or_default(),' \
        src/data/src/html/templates.rs; then
    echo "the login page's tpl_client_logo_updated may no longer be empty without a client logo: see FuncdAuthShell.svelte"
    fail=1
fi

if [ -d funcd/email/node_modules ] && command -v node >/dev/null; then
    if ! node funcd/email/build.mjs --check; then
        echo "mail templates are stale: run npm run build in funcd/email"
        fail=1
    fi
else
    echo "SKIP mail template check: no node or funcd/email/node_modules"
fi

if [ "$fail" -ne 0 ]; then
    exit 1
fi
echo "funcd guard: ok"
