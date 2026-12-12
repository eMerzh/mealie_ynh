# Mealie for YunoHost

[Mealie](https://mealie.io) is a self-hosted recipe manager and meal planner.
This package installs it on a [YunoHost](https://yunohost.org) server.

**Shipped version:** 3.33.0~ynh1

```bash
sudo yunohost app install <URL of this repository>
```

## Good to know

- **A dedicated domain is required**: Mealie cannot be served from a subpath.
- **The install builds from source**, as upstream only publishes Docker images.
  It takes several minutes and about 3 GB of free RAM. Only `amd64` and `arm64`
  are supported.
- **Users are YunoHost's**: whoever is logged in on YunoHost is logged in on
  Mealie (SSO), and the mobile apps take the YunoHost username and password
  (LDAP). Someone's very first login has to be typed on Mealie's login page,
  which creates their account. The user chosen at install is Mealie's
  administrator.
- **`/api` is public**, so that the mobile apps and integrations such as Home
  Assistant can authenticate with a Mealie API token.
- **SQLite only**, which upstream recommends for up to about 20 users.
- **Settings**: AI providers (API key, model...) are set in Mealie's own group
  settings. Mealie's other options are environment variables, to put in
  `/var/www/mealie/local.env`, which upgrades never touch.

More in [doc/ADMIN.md](./doc/ADMIN.md).

## How the package works

The SSO uses Mealie's reverse-proxy authentication: on `/api/auth/reverse-proxy`,
and only there, NGINX forwards the name of the user SSOwat has identified, along
with a secret that only NGINX and Mealie know (see `conf/nginx.conf`).

`scripts/_common.sh` holds the two other things specific to Mealie:

- `mealie_build` follows upstream's Dockerfile, without Docker: it compiles the
  web interface with pnpm, packages it with the backend as a wheel, and installs
  that wheel with [uv](https://docs.astral.sh/uv/) in a virtualenv, on the Python
  version Mealie requires. Sources and build tools are deleted afterwards.
- `mealie_hand_over_seeded_admin` turns the administrator Mealie creates on its
  first start, whose password is public, into the account of the YunoHost user
  chosen at install.

## Testing

Static checks, with [package_linter](https://github.com/YunoHost/package_linter):

```bash
python3 package_linter.py /path/to/mealie_ynh
```

### On a throwaway YunoHost, on a Mac

[Lima](https://lima-vm.io) runs a real YunoHost in a Debian VM, for free. The VM
only sees this folder, and `*.localhost` names need no DNS: once it runs, the
YunoHost portal is at <https://ynh.localhost/yunohost/sso> and Mealie at
<https://mealie.ynh.localhost>, behind a self-signed certificate.

Run this from this folder, on the Mac:

```bash
brew install lima

# Debian 12, with the VM's ports 80 and 443 (and no other) on the Mac's localhost
limactl create --name=ynh-test --cpus=4 --memory=6 --disk=20 --containerd=none --tty=false \
  --mount-only "$PWD" \
  --set '.portForwards=[{"guestPort":443},{"guestPort":80},{"guestPortRange":[1,65535],"proto":"any","ignore":true}]' \
  template:debian-12
limactl start ynh-test

alias ynh='limactl shell ynh-test sudo'
PASSWORD='Choose-a-long-one-42'

# Lima comes in through SSH, which YunoHost only opens to its own groups
ynh usermod --append --groups root "$USER"

# YunoHost, with alice as its administrator and bob as a regular user
ynh bash -c 'curl -fsSL https://install.yunohost.org | bash -s -- -a'
ynh yunohost tools postinstall -d ynh.localhost -u alice -F 'Alice Liddell' -p "$PASSWORD" --ignore-dyndns
ynh yunohost user create bob -F 'Bob Builder' -p "$PASSWORD" -d ynh.localhost
ynh yunohost domain add mealie.ynh.localhost

# Mealie, from this folder
ynh yunohost app install "$PWD" --force \
  --args 'domain=mealie.ynh.localhost&init_main_permission=all_users&admin=alice'
```

What to look at:

- Logged in on the portal as alice, Mealie opens without asking anything. As bob,
  it asks for his YunoHost password once, and never again.
- `ynh systemctl status mealie` and `ynh journalctl -u mealie` show no error.
- *Settings > Admin Settings > Site Settings* sends a test e-mail, which arrives
  in alice's mailbox: `ynh grep -rl Mealie /var/mail/alice`.

After a change to the package, and to check that a backup can be restored:

```bash
ynh yunohost app upgrade mealie -f "$PWD" --force

ynh yunohost backup create --apps mealie -n mealie-test
ynh yunohost app remove mealie
ynh yunohost backup restore mealie-test --apps mealie --force
```

Throw everything away with `limactl delete --force ynh-test`.
