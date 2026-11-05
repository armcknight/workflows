#!/usr/bin/env bash
# Uploads a built static site to its S3 bucket, clears CloudFront, and records
# what is live. It runs in the site's directory. It uploads as templatr's
# static-site component does with `make site deploy`.
#
#   OUTPUT           The built site, relative to the current directory, such as
#                    _site. Required.
#   DOMAIN           The site's domain, such as travel.mcknight.io. Required
#                    unless BUCKET is set.
#   STACK            The CloudFormation stack whose outputs BucketName and
#                    DistributionId name the bucket and the distribution.
#                    Default: site-<DOMAIN with dashes for dots>, the stack of
#                    templatr's static-site component.
#   BUCKET           The bucket. Set it, with DISTRIBUTION_ID, for a site
#                    without such a stack; the stack is then not read.
#   DISTRIBUTION_ID  The CloudFront distribution. Empty with BUCKET set: no
#                    invalidation.
#   IMMUTABLE        Directories under OUTPUT whose file names change with
#                    their contents, such as assets for Vite, separated by
#                    spaces. They are cached for a year.
#   INVALIDATE       The paths to clear from CloudFront, separated by spaces.
#                    Default: /*. Empty: none.
#   STAMP            The DEPLOYED file in the repository, relative to the
#                    current directory, such as DEPLOYED. Empty (the default):
#                    the stamp is uploaded but not committed.
#   NAME             The commit that records the deploy is
#                    "deploy(<NAME>): <commit>". Default: site.
#   AWS_REGION       The stack's region. Default: us-east-1.
#
# AWS credentials come from the environment, as for any AWS CLI command: an
# AWS_PROFILE on a workstation, or the role that GitHub's OIDC provider gives
# on Actions.
#
# It refuses a working tree with uncommitted changes, so that the commit the
# stamp names is what was uploaded. It writes DEPLOYED, the commit and the UTC
# time, into the output first, so that https://<domain>/DEPLOYED says what is
# live with no checkout. Only after the upload succeeds does it copy the stamp
# into the repository and commit it, alone: a failed upload never claims to be
# live. The commit is local; push-stamp.sh pushes it.
#
# Every file but the immutable ones is uploaded with Cache-Control: no-cache,
# so CloudFront asks the bucket whether a page changed before it serves a kept
# copy, and a deploy is visible as soon as the invalidation finishes.
set -euo pipefail
# shellcheck source=SCRIPTDIR/../lib.sh
. "$(dirname "$0")/../lib.sh"

: "${OUTPUT:?Set OUTPUT to the built site, such as _site.}"
DOMAIN="${DOMAIN:-}"
BUCKET="${BUCKET:-}"
DISTRIBUTION_ID="${DISTRIBUTION_ID:-}"
IMMUTABLE="${IMMUTABLE:-}"
INVALIDATE="${INVALIDATE-/*}"
STAMP="${STAMP:-}"
NAME="${NAME:-site}"
AWS_REGION="${AWS_REGION:-us-east-1}"

output=${OUTPUT%/}
if [ ! -d "$output" ]; then
  error "Nothing to deploy: $output does not exist. Build the site first."
  exit 1
fi

# The stamp is left out: every deploy rewrites it, so counting it would stop
# the next deploy over what the last one wrote.
if [ -n "$STAMP" ]; then
  changes=$(git status --porcelain -- . ":!$STAMP")
else
  changes=$(git status --porcelain -- .)
fi
if [ -n "$changes" ]; then
  error "Refusing to deploy: the working tree has uncommitted changes. Commit them, or ignore the build's output, then build again. Otherwise the stamp would name a commit that is not what was uploaded."
  printf '%s\n' "$changes" >&2
  exit 1
fi

if [ -z "$BUCKET" ]; then
  if [ -z "$DOMAIN" ]; then
    error "Set DOMAIN, or BUCKET for a site without a stack."
    exit 2
  fi
  STACK="${STACK:-site-$(printf '%s' "$DOMAIN" | tr . -)}"
  stack_output() {
    aws cloudformation describe-stacks --stack-name "$STACK" --output text \
      --query "Stacks[0].Outputs[?OutputKey=='$1'].OutputValue | [0]" \
      --region "$AWS_REGION" --no-cli-pager
  }
  if ! BUCKET=$(stack_output BucketName) || [ "$BUCKET" = None ] || [ -z "$BUCKET" ]; then
    error "There is no stack $STACK with a BucketName output in $AWS_REGION. Set STACK, or BUCKET and DISTRIBUTION_ID."
    exit 1
  fi
  DISTRIBUTION_ID=$(stack_output DistributionId)
  if [ "$DISTRIBUTION_ID" = None ]; then
    DISTRIBUTION_ID=""
  fi
fi

sha=$(git rev-parse HEAD)
printf '%s\n%s\n' "$sha" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$output/DEPLOYED"
echo "Deploying ${DOMAIN:-$BUCKET} at $sha, from $output to s3://$BUCKET."

sync() {
  aws s3 sync "$@" --no-cli-pager
}
forever='public, max-age=31536000, immutable'
excludes=()
for directory in $IMMUTABLE; do
  directory=${directory%/}
  if [ -d "$output/$directory" ]; then
    # New files first, so that a page never asks for a file that is not there.
    sync "$output/$directory" "s3://$BUCKET/$directory" --cache-control "$forever"
  fi
  excludes+=(--exclude "$directory/*")
done
# The ${...+...} form, because bash 3.2 on macOS fails on an empty array under set -u.
sync "$output" "s3://$BUCKET" ${excludes[@]+"${excludes[@]}"} --cache-control no-cache --delete
for directory in $IMMUTABLE; do
  directory=${directory%/}
  if [ -d "$output/$directory" ]; then
    sync "$output/$directory" "s3://$BUCKET/$directory" --cache-control "$forever" --delete
  fi
done

if [ -n "$INVALIDATE" ] && [ -n "$DISTRIBUTION_ID" ]; then
  # set -f keeps the shell from expanding /* against the local files.
  set -f
  # shellcheck disable=SC2086 # One argument per path.
  aws cloudfront create-invalidation --distribution-id "$DISTRIBUTION_ID" --paths $INVALIDATE \
    --query Invalidation.Id --output text --no-cli-pager >/dev/null
  set +f
  echo "Cleared $INVALIDATE from the distribution $DISTRIBUTION_ID."
fi
summary "Deployed \`$(printf '%s' "$sha" | cut -c1-12)\` to \`s3://$BUCKET\`${DOMAIN:+ for https://$DOMAIN}."

if [ -z "$STAMP" ]; then
  exit 0
fi

# Only now that the upload succeeded does the repository say this is live.
cp "$output/DEPLOYED" "$STAMP"
echo "Stamped $STAMP: $sha."

# The tree was clean before the upload, so the stamp is the only thing that may
# differ. Anything else moved underneath the deploy, and is for a person to look
# at, not for this to commit.
unexpected=$(git status --porcelain -- . ":!$STAMP")
if [ -n "$unexpected" ]; then
  error "Deployed, but something other than $STAMP changed, so the stamp was not committed. Look at these, then commit it yourself."
  printf '%s\n' "$unexpected" >&2
  exit 1
fi

if [ -z "$(git status --porcelain -- "$STAMP")" ]; then
  echo "$STAMP is unchanged; nothing to commit."
else
  git add -- "$STAMP"
  git commit --quiet --only -m "deploy($NAME): $(printf '%s' "$sha" | cut -c1-12)" -- "$STAMP"
  echo "Committed the stamp as $(git rev-parse --short HEAD)."
fi
