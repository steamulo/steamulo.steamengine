![Build Status](https://github.com/STEAMULO/ansible-role-steamengine/actions/workflows/test.yml/badge.svg?branch=master)

Steamengine
=========

This role provides production grade installation and deployment workflow for nodejs, tomcat, play, springboot, symfony and static files.

Role Variables
------------

Here are the main variables that should be set :

```yaml
# Project name. This is also the base path of the project installation and the system user used to manage the project.
# Default is default_project.
steamengine_project_name: "default_project"

# Project type, should be a value in "static", "springboot", "nodejs", "tomcat", "play".
# No default value but mandatory
steamengine_project_type:

# Url of the build that will be deployed.
# No default value and not mandatory. Nothing will be deployed if missing.
steamengine_build_url:

# Checksum of the build. Should be in the following format : "<algorithm>:<checksum>"
# No default value, mandatory if steamengine_build_url is set.
steamengine_build_checksum:

# Project configuration.
# No default value and not mandatory.
steamengine_project_configuration:

# Name of the project default configuration file.
# File content is merged with steamengine_project_configuration variable.
# Variables defined in steamengine_project_configuration override those defined in the base file.
# Used only for tomcat and springboot project type
# No default value and not mandatory.
steamengine_project_configuration_base_name:

# Public ssh keys that will be added to the project user.
# Default is empty.
steamengine_project_ssh_keys: []

# If you want use PM2 from a specific version of node install with nvm
# Do not declare, if you want use classic PM2 binary.
steamengine_project_nvm_version: v18.17.0
```

Example Playbook
------------

Examples for different project types can be found under the molecule folder:
* [Node.js](molecule/nodejs/converge.yml)
* [Play](molecule/play/converge.yml)
* [SpringBoot](molecule/springboot/converge.yml)
* [Static](molecule/static/converge.yml)
* [Tomcat](molecule/tomcat/converge.yml)
* [Drupal](molecule/drupal/converge.yml)
* [Symfony](molecule/symfony/converge.yml)
* [Wordpress](molecule/wordpress/converge.yml)

The steamengine script
------------

The role installs the script in `/opt/steamengine/<project>/steamengine`, owned by root. `/<project>/bin/steamengine` is a
link to it: keep calling `/<project>/bin/steamengine <command>`, without `sudo` in front. The script asks for sudo itself, and
`sudo /<project>/bin/steamengine` is refused.

Commands that read or run the project's files do so as the project's account or as the application. Commands of
`steamengine_wrapper_scripts_extra` and `steamengine_crons` still run as root unless `run_as_app_user: true`: set it on every
command that runs the project's code (`bin/console`, `drush`, a script of the build).

Updating a machine from version 2.10.3 or older, which is recommended: play the `steamengine_structure` and
`steamengine_runtime` tags (or the whole role) before, or with, the first deployment. `steamengine_deploy` alone fails there, as
the script is not installed yet. From a version older than 2.7.0, stop a nodejs, springboot or tomcat application first: 2.7.0
moved the application account's home, and `usermod` refuses while one of its processes runs.

`tests/wrapper/run.sh` deploys every project type in a container and checks the script's owner, its sudo rule and its commands.

Development
------------

This role use the [molecule framework](https://molecule.readthedocs.io/en/stable/) in order to simplify the development process.

Requirements:
* [Python 3](https://www.python.org/download)
* [Docker](https://docs.docker.com/get-docker/)

Setup your local environnement with python virtualenv prior to using molecule : `. venv.sh`

This command will create a virtual env, activate it and download python dependencies.

Use ```molecule converge -s <project_type>``` to create a local environnement and ```molecule login -s <project_type>``` to log into the test machine.

Before any commit ensure that every test are passing with ```molecule test --all```

License
------------

BSD

Author Information
------------

Steamulo - www.steamulo.com
