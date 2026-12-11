#!/bin/bash

#=================================================
# COMMON VARIABLES AND CUSTOM HELPERS
#=================================================

# Sources, build tools and their caches. Deleted once Mealie is built.
build_dir="$install_dir/build"

# Run a build step as the app user, from $build_dir: YunoHost runs scripts from a
# directory that user cannot read. HOME points there too, so that the caches of
# npm, pnpm and uv are thrown away along with it.
_build_exec() {
    ynh_hide_warnings ynh_exec_as_app env --chdir="$build_dir" "HOME=$build_dir" "$@"
}

# Compile the web interface and move it where the backend packages it from.
_build_frontend() {
    # The pnpm version upstream builds with, e.g. "pnpm@12.24.0"
    local pnpm
    pnpm="$(jq --raw-output '.packageManager' "$build_dir/frontend/package.json")"

    _build_exec npx --yes "$pnpm" --dir "$build_dir/frontend" clean-install
    _build_exec npx --yes "$pnpm" --dir "$build_dir/frontend" generate

    # frontend/dist is a symlink into Nuxt's output directory, hence --dereference
    cp --recursive --dereference "$build_dir/frontend/dist" "$build_dir/mealie/frontend"
}

# Install Mealie and the dependencies pinned in upstream's uv.lock in a virtualenv.
_build_backend() {
    # The sources say "develop"; upstream stamps its releases the same way
    echo "__version__ = \"v$(ynh_app_upstream_version)\"" > "$build_dir/mealie/__init__.py"

    # --no-editable: install Mealie as a wheel, so that the sources can be deleted
    # --managed-python: download the Python version Mealie requires
    _build_exec env \
        "UV_PROJECT_ENVIRONMENT=$install_dir/venv" \
        "UV_PYTHON_INSTALL_DIR=$install_dir/python" \
        "$build_dir/.uv/uv" sync --project "$build_dir" --frozen --no-dev --no-editable --managed-python
}

# Fetch the language model of the ingredient parser, with upstream's own script.
_fetch_nltk_data() {
    _build_exec env "NLTK_DATA=$install_dir/nltk_data" bash "$build_dir/docker/setup_nltk_data.sh"
}

# Build Mealie from source into $install_dir. Upstream only publishes Docker
# images, so this follows the steps of its Dockerfile.
mealie_build() {
    ynh_setup_source --dest_dir="$build_dir" --full_replace
    ynh_setup_source --dest_dir="$build_dir/.uv" --source_id="uv"
    chown -R "$app:$app" "$build_dir"

    _build_frontend
    _build_backend
    _fetch_nltk_data

    ynh_safe_rm "$build_dir"

    # On Debian 13, files created through sudo are group-writable, and NLTK
    # refuses to load its data from a directory that is
    chmod -R go-w "$install_dir"
}

# YunoHost only has logos for the apps of its catalog: give it the icon Mealie ships.
mealie_set_logo() {
    yunohost user permission update "$app.main" --output-as none \
        --logo "$install_dir"/venv/lib/python*/site-packages/mealie/frontend/icons/android-chrome-512x512.png
}

# On its first start, Mealie creates an administrator with well-known credentials.
# Turn that account into the LDAP account of the YunoHost user chosen at install:
# they are administrator from their first login, and no default password remains.
mealie_hand_over_seeded_admin() {
    local api="http://127.0.0.1:$port/api"
    local token seeded_admin handed_over_admin

    token="$(curl --fail --silent --show-error "$api/auth/token" \
        --data-urlencode "username=changeme@example.com" \
        --data-urlencode "password=MyPassword" \
        | jq --raw-output '.access_token')"
    [ -n "$token" ] || ynh_die "Could not log in as the administrator seeded by Mealie"

    seeded_admin="$(curl --fail --silent --show-error "$api/users/self" \
        --header "Authorization: Bearer $token")"

    handed_over_admin="$(jq \
        --arg username "$admin" \
        --arg full_name "$(ynh_user_get_info --username="$admin" --key=fullname)" \
        --arg email "$(ynh_user_get_info --username="$admin" --key=mail)" \
        '.username = $username | .fullName = $full_name | .email = $email | .authMethod = "LDAP"' \
        <<< "$seeded_admin")"

    curl --fail --silent --show-error --output /dev/null \
        --request PUT "$api/users/$(jq --raw-output '.id' <<< "$seeded_admin")" \
        --header "Authorization: Bearer $token" \
        --header "Content-Type: application/json" \
        --data "$handed_over_admin"
}
