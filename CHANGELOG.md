# Changelog

## [0.1.0-b](https://github.com/mmrajput/azure-platform-engineering/compare/v0.1.0-a...v0.1.0-b) (2027-01-01)


### Features

* **bootstrap:** add tfstate-global and move the bootstrap state ([#68](https://github.com/mmrajput/azure-platform-engineering/issues/68)) ([f1d9481](https://github.com/mmrajput/azure-platform-engineering/commit/f1d94813d8efc3dd8acdf86245e4c3ff90d32ac2))
* **bootstrap:** enable container soft delete on the state account ([#62](https://github.com/mmrajput/azure-platform-engineering/issues/62)) ([172ae0d](https://github.com/mmrajput/azure-platform-engineering/commit/172ae0df08875bdd680e89836dfd08c6f5597ec3))
* **live:** write root.hcl and the env.hcl files (AB[#85](https://github.com/mmrajput/azure-platform-engineering/issues/85)) ([#74](https://github.com/mmrajput/azure-platform-engineering/issues/74)) ([15689b7](https://github.com/mmrajput/azure-platform-engineering/commit/15689b7bbecce8ae932c47b5d8a4c859a504c67c))


### Bug Fixes

* **claude:** remove stray az config folder, use absolute AZURE_CONFIG_DIR ([#66](https://github.com/mmrajput/azure-platform-engineering/issues/66)) ([4034b06](https://github.com/mmrajput/azure-platform-engineering/commit/4034b0651786d83664af6788898fd262306e163a))

## 0.1.0-a (2026-12-23)


### Features

* **bootstrap:** add azurerm backend and session cost log ([#47](https://github.com/mmrajput/azure-platform-engineering/issues/47)) ([ef8a4d4](https://github.com/mmrajput/azure-platform-engineering/commit/ef8a4d4d40d3582c27b62dafeaa3ba189a89ee5d))
* **bootstrap:** state storage account defined as code ([#46](https://github.com/mmrajput/azure-platform-engineering/issues/46)) ([74c89ab](https://github.com/mmrajput/azure-platform-engineering/commit/74c89ab0d1fd20ef2d966058d1a79d659c7b301d))
* **claude:** add four slash commands ([4821e7b](https://github.com/mmrajput/azure-platform-engineering/commit/4821e7b87e76e4d551e66e05f097fd16c1f5ad9f))
* **claude:** add four slash commands for AB[#10](https://github.com/mmrajput/azure-platform-engineering/issues/10) ([3cb2459](https://github.com/mmrajput/azure-platform-engineering/commit/3cb2459bfa18fab0925eb4aa39ba1953deac3aa8))
* **claude:** add six path-scoped rules ([4d9a6fa](https://github.com/mmrajput/azure-platform-engineering/commit/4d9a6faf515e069199b697003996f67b02c89ec0))
* **claude:** add six path-scoped rules for AB[#9](https://github.com/mmrajput/azure-platform-engineering/issues/9) ([f8743b5](https://github.com/mmrajput/azure-platform-engineering/commit/f8743b5039e7f0d3ed4930113a95245de6f4b2a5))
* **claude:** add three review agents ([530ede1](https://github.com/mmrajput/azure-platform-engineering/commit/530ede1e917dc6ab20375e2a941a97b99a567e26))
* **claude:** add three review agents for AB[#11](https://github.com/mmrajput/azure-platform-engineering/issues/11) ([a329b82](https://github.com/mmrajput/azure-platform-engineering/commit/a329b822b82b508deb86e50ab6bbdfd9db7a259f))
* **release:** set up release-please and the phase 1a release (AB[#38](https://github.com/mmrajput/azure-platform-engineering/issues/38)) ([#53](https://github.com/mmrajput/azure-platform-engineering/issues/53)) ([ed23324](https://github.com/mmrajput/azure-platform-engineering/commit/ed233246b1d3fdf6c3c9a9c4ccdcad2bf1bde196))
* **supply-chain:** add Renovate for version updates and seed images.lock ([#37](https://github.com/mmrajput/azure-platform-engineering/issues/37)) ([0a2f643](https://github.com/mmrajput/azure-platform-engineering/commit/0a2f6434819a2bbd941ebfe871fbb37f4562a563))


### Bug Fixes

* **ci:** add -o flag to unzip to avoid interactive prompt in terraform workflow ([69c2f84](https://github.com/mmrajput/azure-platform-engineering/commit/69c2f842239be3b789b786019f3dd502970860a3))
* **ci:** enable debug logging on Renovate workflow to diagnose images.lock detection ([#39](https://github.com/mmrajput/azure-platform-engineering/issues/39)) ([b70d96d](https://github.com/mmrajput/azure-platform-engineering/commit/b70d96d5519dcc90654394c1306974064c71f1d7))
* **ci:** extract terraform and tflint zips into /tmp to avoid repo directory collision ([8f62682](https://github.com/mmrajput/azure-platform-engineering/commit/8f626825133be3ae1424d65c59a6174facfe2b5f))
* **ci:** pass RENOVATE_REPOSITORIES to Renovate workflow ([#40](https://github.com/mmrajput/azure-platform-engineering/issues/40)) ([4835a6a](https://github.com/mmrajput/azure-platform-engineering/commit/4835a6aca04338fe2ce808bb2b71c90501629b23))
* **mcp:** pin azure-devops MCP to Node.js 20 to fix startup crash ([5e9fe16](https://github.com/mmrajput/azure-platform-engineering/commit/5e9fe16f4bcf61eee02d87c5d11795281fed462e))
* **mcp:** prepend Node 20 bin to PATH so MCP server runs under the right node ([cad319f](https://github.com/mmrajput/azure-platform-engineering/commit/cad319f74ab4adc75d1cbdebe460a4ecb3538a34))
* **supply-chain:** update Renovate config to v45 syntax and go live ([#44](https://github.com/mmrajput/azure-platform-engineering/issues/44)) ([015203c](https://github.com/mmrajput/azure-platform-engineering/commit/015203c093040dd646c5b98f24358d12346604c4))
* **supply-chain:** use customManagers for images.lock in Renovate config ([#38](https://github.com/mmrajput/azure-platform-engineering/issues/38)) ([d2c4de9](https://github.com/mmrajput/azure-platform-engineering/commit/d2c4de9f9143c7106073aa5c5a36fec579fc2a38))
