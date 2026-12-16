#!/usr/bin/env bash
set -o errexit

bundle install
bundle clean

printf '%s-%s\n' "${RENDER_GIT_COMMIT:-local}" "$(date -u +%Y%m%d%H%M%S)" > REVISION

mkdir -p app/assets/builds

SECRET_KEY_BASE_DUMMY=1 bundle exec rails deploy:hydrate

SECRET_KEY_BASE_DUMMY=1 bundle exec rails assets:precompile
SECRET_KEY_BASE_DUMMY=1 bundle exec rails assets:clean
