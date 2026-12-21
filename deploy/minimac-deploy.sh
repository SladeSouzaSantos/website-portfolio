#!/usr/bin/env bash
# Apply a tested static release to the shared MiniMac Nginx. No tunnel/DNS edits.
set -Eeuo pipefail
fail() { echo "ERROR: $*" >&2; exit 1; }
[[ $# -eq 3 || ( $# -eq 4 && "$4" == "--apply" ) ]] || fail "Usage: $0 development|production IMAGE@sha256:DIGEST GIT_SHA [--apply]"
target=$1
image=$2
revision=$3
case "$target" in
  development) branch=dev; project=website-portfolio-dev; host=dev.phasscode.com ;;
  production) branch=master; project=website-portfolio; host=phasscode.com ;;
  *) fail "Unknown environment." ;;
esac
[[ "$image" =~ ^ghcr\.io/sladesouzasantos/website-portfolio@sha256:[a-f0-9]{64}$ ]] || fail "Use the exact published repository digest."
[[ "$revision" =~ ^[a-f0-9]{40}$ ]] || fail "Provide the full tested Git SHA."
dir="/opt/projects/$project"
echo "Plan: $target $dir $host $image $revision"
[[ ${4:-} == "--apply" ]] || exit 0
[[ -d "$dir/.git" ]] || fail "Prepare the reviewed checkout first."
cd "$dir"
[[ $(pwd -P) == "$dir" ]] || fail "Unexpected checkout path."
[[ $(git branch --show-current) == "$branch" ]] || fail "Wrong checkout branch."
[[ $(git rev-parse HEAD) == "$revision" ]] || fail "Wrong checkout revision."
[[ -z $(git status --porcelain) ]] || fail "Checkout has changes."
[[ ! -e dist || -L dist ]] || fail "Back up the existing physical dist directory before migration."
[[ ! -L nginx.conf ]] || fail "Unexpected Nginx config symlink."
template="$dir/deploy/nginx.$target.conf"
[[ -f "$template" ]] || fail "Missing environment configuration."
if [[ -e nginx.conf ]]; then
  cmp -s "$template" nginx.conf || fail "Existing nginx.conf differs; reconcile it explicitly."
fi
proxy=(docker compose -f /opt/docker-stack/proxy/nginx/docker-compose.yml exec -T nginx)
exec 9>/opt/projects/.static-nginx-deploy.lock
flock -n 9 || fail "Another static activation is running."
"${proxy[@]}" test -d "$dir"
"${proxy[@]}" nginx -t
docker pull "$image"
[[ $(docker image inspect --format '{{ index .Config.Labels "org.opencontainers.image.revision" }}' "$image") == "$revision" ]] || fail "Image revision differs."
mkdir -p .releases
[[ ! -L .releases ]] || fail "Unexpected releases symlink."
release=$(mktemp -d "$dir/.releases/$revision.XXXXXXXX")
cid=''
previous=$(readlink dist || true)
[[ -z "$previous" || "$previous" == .releases/* ]] || fail "Existing dist does not reference a managed release."
if [[ -n "$previous" ]]; then
  [[ -s "$previous/index.html" ]] || fail "Existing release is incomplete."
fi
created_config=0
activated=0
tmp_link="$dir/.dist-next-$$"
tmp_conf="$dir/.nginx-next-$$"
cleanup() {
  code=$?
  trap - EXIT
  set +e
  [[ -z "$cid" ]] || docker rm "$cid" >/dev/null
  rm -f -- "$tmp_link" "$tmp_conf"
  if [[ $code -ne 0 && $activated -eq 1 ]]; then
    if [[ -n "$previous" ]]; then
      ln -s "$previous" "$tmp_link" && mv -Tf "$tmp_link" dist || echo "CRITICAL: restore dist manually." >&2
    else
      rm -f -- dist
    fi
    [[ $created_config -eq 0 ]] || rm -f -- nginx.conf
    "${proxy[@]}" nginx -t && "${proxy[@]}" nginx -s reload || echo "CRITICAL: check shared Nginx manually." >&2
  fi
  exit "$code"
}
trap cleanup EXIT
mkdir "$release/dist"
cid=$(docker create "$image")
docker cp "$cid:/usr/share/nginx/html/." "$release/dist/"
docker rm "$cid" >/dev/null
cid=''
[[ -s "$release/dist/index.html" ]] || fail "Missing release index.html."
[[ -z $(find "$release/dist" -type l -print -quit) ]] || fail "Unexpected symlink in release."
chmod -R a+rX "$release"
chmod a+x "$release"
expected=$(sha256sum "$release/dist/index.html" | cut -d' ' -f1)
ln -s "${release#"$dir/"}/dist" "$tmp_link"
activated=1
mv -Tf "$tmp_link" dist
if [[ ! -e nginx.conf ]]; then
  created_config=1
  install -m 0644 "$template" "$tmp_conf"
  mv -T "$tmp_conf" nginx.conf
fi
"${proxy[@]}" nginx -t
"${proxy[@]}" nginx -s reload
# Reload is asynchronous: old workers may briefly serve the previous/default vhost.
# Retry both transient transport errors and successful responses with the wrong body.
# Do not promote the release until the exact new index passes the HTTP assertion.
ready=0
last_result='no successful response'
for attempt in {1..30}; do
  if actual=$(curl --noproxy '*' -fsS --connect-timeout 2 --max-time 3 \
    --http1.1 -H 'Connection: close' -H 'Accept-Encoding: identity' \
    -H "Host: $host" http://127.0.0.1/ | sha256sum | cut -d' ' -f1); then
    if [[ "$actual" == "$expected" ]]; then
      ready=1
      echo "Shared proxy served expected release (attempt $attempt)."
      break
    fi
    last_result="body SHA256 $actual"
  else
    last_result='HTTP request failed'
  fi
  if (( attempt < 30 )); then sleep 1; fi
done
if (( ready != 1 )); then
  echo "Expected index SHA256: $expected; last probe: $last_result" >&2
  fail "Shared proxy did not serve the expected release within the readiness window."
fi
echo "Verified local release: $host $revision"
echo "Cloudflare publication and public smoke are separate operator steps."
