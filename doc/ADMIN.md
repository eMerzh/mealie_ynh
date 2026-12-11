## Configuration

AI providers (API key, model...) are set in Mealie itself, in the settings of
each group.

The other options are the environment variables of
[upstream's configuration reference](https://docs.mealie.io/documentation/getting-started/installation/backend-config/).
Put yours in `__INSTALL_DIR__/local.env`, a file you create and that upgrades
never touch, then restart the app:

```bash
echo "ALLOW_SIGNUP=true" >> __INSTALL_DIR__/local.env
systemctl restart __APP__
```

They take precedence over `__INSTALL_DIR__/.env`, which belongs to the package:
upgrades regenerate it.

## Users

Mealie's accounts are those of the YunoHost users allowed on the app's `main`
permission:

- An account is created the first time its owner logs in on Mealie's login page
  with their YunoHost username and password, which are checked against LDAP.
- From then on, being logged in on YunoHost is enough: Mealie logs them in by
  itself (SSO).
- The mobile apps and other API clients take the same username and password, or
  a Mealie API token.

Logging out of YunoHost does not close a Mealie session that is already open in
a browser, and logging out of Mealie only lasts until Mealie is opened again
while logged in on YunoHost.

Taking someone off the permission stops their password logins, but not what
they already have: delete their account in Mealie too, as their open sessions
and API tokens stay valid, and so does their SSO login when the app is open to
visitors.

Administrators are managed in Mealie itself, under
*Settings > Admin Settings > Users*.

## Data

Everything lives in `__DATA_DIR__`: the SQLite database, the recipe images and
Mealie's own backups. PostgreSQL is not supported by this package.

## Logs

```bash
journalctl -u __APP__
```

Mealie also writes a more detailed log to `__DATA_DIR__/mealie.log`.
