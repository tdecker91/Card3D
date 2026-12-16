# Contributing to Card3D

Contributions are welcome! Please follow these steps to ensure your code meets project standards:

## How to Contribute

- **Fork the repository** and create your branch from `main`.
- **Make your changes** with clear, descriptive commit messages.
- **Test your changes** locally before submitting a pull request.
- **Open pull request** with a clear description of your changes. Add relevant screenshots or video if helpful


## Linting GDScript
We use `gdlint` to help maintain code quality and consistency.

See [gdtoolkit](https://github.com/Scony/gdtoolkit) for installation and usage instructions.

To lint and check formatting:

```bash
gdlint addons reel tests
gdformat --check --line-length 100 addons reel tests
```

To run the tests (Godot 4.5 or later):

```bash
godot --headless --path . --script res://tests/run_tests.gd
```


## Guidelines

- Ensure all code passes linting and formatting checks.
- Make sure the pipeline passes on GitHub Actions.
- Add clear documentation and comments to new features.
