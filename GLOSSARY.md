# kancha

A tool that runs coding agents inside one Lima VM per group of repos, so the agent holds narrowly scoped credentials and the host stays clean.

## Language

**Set**:
The repos you would trust the same agent with, plus the resources and forwarded ports of the one VM that runs them. It is written as a Lima YAML file named after its VM.
_Avoid_: Config, profile, project, environment

**Set file**:
The YAML file that defines a Set, at `<sets directory>/<set>.yaml`. Its file name is the VM name.
_Avoid_: Config file, config

**VM**:
The Lima virtual machine created from a Set. Each Set has exactly one.
_Avoid_: Box, instance, sandbox
