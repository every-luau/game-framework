# Supply

Syncs game passes and developer products to Roblox with Open Cloud, and writes the
`Products.luau` module the game reads at runtime.

## Files

| file              | who edits it                                                              |
| ----------------- | ------------------------------------------------------------------------- |
| `Places.toml`     | you: target universe per environment, and where the generated module goes |
| `Products.luau`   | you: game pass and developer product definitions                          |
| `ProductIds.json` | Supply: the IDs it assigned, per environment                              |
| `Supply.luau`     | nobody: the tool                                                          |

## Setup

Put your Open Cloud key in the repo-root `.env`:

```
SUPPLY_API_KEY=...
```

Set your universe IDs in `Places.toml`:

```toml
default = "dev"
output = "addons/shared/Products.luau"

[environments.dev]
universe = 111111111

[environments.prod]
universe = 222222222
```

`output` is a filesystem path. Rojo mounts `addons/shared` at `ReplicatedStorage/Framework`,
so `addons/shared/Products.luau` is `require("@framework/Products")` in game.

## Commands

| command                             | effect                                        |
| ----------------------------------- | --------------------------------------------- |
| `lpm run supply status [dev\|prod]` | print what a sync would do, no network        |
| `lpm run supply sync [dev\|prod]`   | create / adopt / update resources, record IDs |
| `lpm run supply generate`           | rewrite `output` from `ProductIds.json`       |

A sync adopts a resource by exact name when one exists, otherwise creates it, then
records the ID. Removing a definition from `Products.luau` does not delete the Roblox
resource.

## In game

```luau
local Products = require("@framework/Products")

MarketplaceService:PromptGamePassPurchase(player, Products.GamePasses.VIP)
MarketplaceService:PromptProductPurchase(player, Products.Products.Coins1000)
```

`Products.environment` is the environment the running place resolved to.
