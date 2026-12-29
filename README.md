# ULX4

An admin mod for Garry's Mod with a rewritten core, UCL permission groups, an in-game admin panel, and a compatibility layer for older ULX3 / ULib addons. This repository is the base addon version without server-specific group seeds.

## Install

Put this folder in `garrysmod/addons/ulx4`.

## License

MIT. See [LICENSE](LICENSE). `lua/lib/tableshape.lua`, `lua/ulx4/compat/cami_*.lua` and the utility modules under `lua/ulx/sh_*.lua` carry their own attributions in the license file.

The `ULib.*` / `ulx.*` names exported by `lua/ulx4/compat/legacy_ulib.lua` reproduce ULib's documented public API so that existing ULX3 addons keep loading. The implementation is original; the permission, ban, chat and group logic it reaches is ULX4's own.
