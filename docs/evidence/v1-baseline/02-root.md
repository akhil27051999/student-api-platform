# v1 baseline 02: container runs as root

**Proves:** the v1 image sets no `USER`, so its process runs as UID 0.

Captured 2026-12-06 03:58 IST, from session log `2026-12-06.log.`.

```text
$ docker image inspect akhilthyadi/flask-app:d592f0d --format '{{.Config.Entrypoint}} {{.Config.Cmd}} {{.Config.User}}'
[] [gunicorn app.wsgi:app]

$ docker run --rm --entrypoint id akhilthyadi/flask-app:d592f0d
uid=0(root) gid=0(root) groups=0(root),0(root),1(bin),2(daemon),3(sys),4(adm),6(disk),10(wheel),11(floppy),20(dialout),26(tape),27(video)
```

- `Config.User` is empty, so the default user is root.
- `Entrypoint` is empty and the app starts via `Cmd`. That means `docker run <image> id` would also have replaced the command without `--entrypoint`.
- Beyond uid 0, the process is also in the `disk`, `adm` and `wheel` groups.
