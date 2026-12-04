---
applyTo: "**/*.gd,**/*/gd.uid,**/*.tscn,**/*.tres"
---

## Basic rules
- When reading/writing files on the system, never reach out from the repository directory. In all filepaths described below, the root folder represents the repository's root folder, not the system root folder, so i.e. /docs/godot/ is in fact (repository root folder)/docs/godot. 

## Documentation
- For Godot documentation and coding naming convention, there is an offline Godot documentation in /docs/godot folder. If there is no such folder, please use https://docs.godotengine.org/ instead
- For project-specific documentation (like design documentation), search .drawio or .md files in the /docs/project folder.
- For unit/integration tests, check the GUT documentation at (repository root)/docs/gut folder. If it's not there, use https://gut.readthedocs.io/en/v9.6.0/#
- Other project features are documented in [README.md](../../README.md)

## Project structure
- */addons* contains custom or external addons to the project. Never change anything in this folder, you can only read the files.
- */audio* contains all the imported sound sources for the game.
- */docs* contains all the documentation for the project and related files.
- */resources* contains resource objects that can be dynamically loaded into scenes.
- */scenes* contains all .tscn objects. If you'll create a new scene as a part of feature implementation, you can also create subfolders for better readability.
- */scripts* contatins all GDScript files (.gd). If you'll create a new GDscript as a part of feature implementation, you can create subfolders as well.
- */sprites* contains all graphical 2D sprites to use in the game. If you would like to change any of those files, always ask the user for permission first.
- */tests* contains all tests for the project
    - */tests/unit* contains unit tests
    - */tests/integration* contains integration tests
- *project.godot* includes project settings for the game project.

## Useful commands
- The command for starting the engine with proper path should be included in /docs/path_to_godot.txt file. If the file is not present, inform the programmer that the path_to_godot.txt file is missing.

## Production hints
- When asked about implementing a feature, try finding the corresponding feature name in game design documentation. If you find a matching part in the documentation, compare it with user's description and ask them, if they want to use the scheme described in the design documents. If yes, include the information from the design document in your planning process. If the user doesn't want it to be used, then follow user's description.

- If you're implementing a new feature, make unit and integration tests using GUT for its parts if necessary or when asked by the user. If you're adding code to a feature which includes unit/integration tests, create tests for the new code as well. If you're editing code which already has unit tests, check  