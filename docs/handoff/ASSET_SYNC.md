# Syncing models, textures and sounds

They are too big for git, so they are zips on the [Releases page](https://github.com/NeverDieInVain/never-die-in-vain/releases). `ASSET_MANIFEST.txt`, which is in git, lists every file and the zip it's in. `tools/assets.py` keeps your folder in step with that list. You don't need to open the zips yourself.

Run it in the project folder. It needs Python 3 and, for uploading, GitHub's `gh` tool.

## Which command
| When | Run |
|---|---|
| You just cloned the repo (about 10 GB) | `python tools/assets.py get` |
| You pulled, or switched to someone's branch | `python tools/assets.py get` |
| You want only one folder or file | `python tools/assets.py get assets/tsf` |
| You need the Blender and other source files | `python tools/assets.py get --sources` |
| You added or changed a model, texture or sound | `python tools/assets.py put` |
| You want to upload only some of it | `python tools/assets.py put assets/tsf/new` |
| You want to drop your own change to a file | `python tools/assets.py get --replace path/to/file` |

`get` downloads only what is missing or out of date. It keeps files you changed yourself, and it never deletes any.

## Sharing a new model or sound
1. Say which file you're working on. Two people's changes to one model can't be merged.
2. Put the file in place and open the project in Godot once, so it gets its `.import` file.
3. First time only: `winget install GitHub.cli`, then `gh auth login`. You need write access to the repo.
4. Run `python tools/assets.py put`. Read the list it shows, then answer `y`. **The files become public, for good.** Upload only what you made or may share.
5. Commit `ASSET_MANIFEST.txt` and the `.import` files with your code, and open the pull request.
6. Record who made it and its licence in [ASSETS_AND_LICENCES.md](ASSETS_AND_LICENCES.md).

Reviewers check out your branch and run `get`.

**No write access?** Open the pull request with the code and link the files in it. Someone with access can upload them.

## If something looks wrong
| You see | Do |
|---|---|
| `FAILED`, or it stopped halfway | Run it again. It carries on from where it was |
| `Kept N files you changed` | Nothing, if you meant to change them. Otherwise `get --replace` with their paths |
| `earlier upload, not a change of yours` | Your copy is old. Run `get` |
| `Left out N files that may not be public` | They are on the held-back list. Don't share them another way |
| `GitHub refused` | Run `gh auth login`, or ask for write access |
| `HOLDS A FOLDER PATH WITH A USER NAME` | The file has your PC's folder path inside. Answer `N` and export it again without it |
| A merge conflict in `ASSET_MANIFEST.txt` | Keep both sides' lines. If both have the same file, choose one version, then run `get` |
| A scene reports a missing model | Run `get`, then `godot --headless --path . --import` |

To remove an asset, delete its line from `ASSET_MANIFEST.txt`. The zip stays up, because older commits still need it.
