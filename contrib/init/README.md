# Init

Sample configuration files for:

```
systemd: ant.service
```

## systemd

Add the example `ant.service` file to `/etc/systemd/system/` and modify it according to your system and user configuration. Use the following commands to interact with the service:

```bash
# Enable ant to automatically start on system boot
systemctl enable ant

# Start ant
systemctl start ant

# Restart ant
systemctl restart ant

# Stop ant
systemctl stop ant
```

Systemd will attempt to restart ant automatically if it crashes or otherwise stops unexpectedly.
