---
Site: https://developer.adobe.com/open/magento
Updated: 2026-12-27
---

# Magento2/Mage-OS

This adds some additional tools for [Magento2]/[Mage-OS].

Mainly adding my own script [mage](https://github.com/GrimLink/mage), for what mage adds please see the repo at https://github.com/GrimLink/mage

It also adds:

- [n98-magerun2](https://github.com/netz98/n98-magerun2),
  this will be available in your terminal as: `n98-magerun2`, `magerun2` or via mage as `mage run`
- [magento-cache-clean](https://github.com/mage2tv/magento-cache-clean),
  this will be available in your terminal as: `cache-clean.js -w` or via mage as `mage watch`

[Mage-OS]: https://mage-os.org/
[Magento2]: https://github.com/magento/magento2

## Install

Sets up all required services for Magento2 development. Installs and starts Mailhog, Redis, and Opensearch, and configures Valet with PHP 8.4, proxies, and the default project folder.

```sh
./magento/install.sh
```

## Setup

Installs the CLI tools: `mage`, `n98-magerun2`, and `magento-cache-clean`.

```sh
./magento/setup.sh
```

## Varnish

A temporary Varnish in front of one Magento site, to test full page caching and purges the way production runs them. It runs in Docker (OrbStack) and uses the plain http server Valet already has for every secured site (`127.0.0.1:60`) as backend, so nginx and the site stay untouched.

The command is `magento-varnish` from `bin` (synced to `~/bin` by `./bin/setup.sh`). Run it from the Magento root.

### 1. Start

Start OrbStack, then:

```sh
magento-varnish start
```

This generates the Magento VCL into `var/varnish/default.vcl` (backend `host.docker.internal:60`, no health probe, purges allowed from any address), starts the container `varnish-<folder name>` on `127.0.0.1:6081` and switches Magento to Varnish (`system/full_page_cache/caching_application` 2 and `http_cache_hosts` `127.0.0.1:6081`).

### 2. Turn off what blocks caching

Varnish only caches what Magento marks as public. A debug toolbar that injects itself into the page usually sends `no-store`, so every page shows `X-Magento-Cache-Debug: UNCACHEABLE`. Turn it off while testing, for example the Siteation debug bar:

```sh
mage config:set siteation_debugbar/general/enabled 0 && mage cache:clean config
```

### 3. Request pages through Varnish

Varnish speaks plain http, so send the site host and tell Magento the request was https:

```sh
curl -sI -H 'Host: example.test' -H 'X-Forwarded-Proto: https' http://127.0.0.1:6081/
```

In developer mode `X-Magento-Cache-Debug` shows `MISS` on the first request and `HIT` after. To compare with what the backend renders right now, send the same request to `http://127.0.0.1:60/`. In Varnish mode the backend leaves ESI tags in the page (the menu, for example) that only Varnish fills in.

### 4. Watch purges

```sh
magento-varnish purges
```

Shows every PURGE request Magento sends. `docker exec varnish-<folder name> varnishstat -1 -f MAIN.bans` counts them.

### 5. Stop

```sh
magento-varnish stop
```

Removes the container and switches Magento back to the built in cache. `http_cache_hosts` stays in `app/etc/env.php`, it is ignored with the built in cache. Turn the debug bar back on if you turned it off.

### Settings

| Variable | Default | What it does |
| --- | --- | --- |
| `VARNISH_PORT` | `6081` | Host port of Varnish |
| `VARNISH_BACKEND_PORT` | `60` | Port of the Valet http server |
| `VARNISH_IMAGE` | `varnish:7.6` | Docker image |

`magento-varnish status` shows the container and the cache setting, `magento-varnish vcl` the path of the generated VCL.

Browsers can not use it directly: the site runs on https and this Varnish has no TLS. Test with `curl`, which is enough to see caching and purges.
