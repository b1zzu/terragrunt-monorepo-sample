# Unit template of every component. The terragrunt.stack.hcl of a component copies it to one directory per
# account and region, where component.hcl is the one of that component.
include "root" {
  path = find_in_parent_folders("root.hcl")
}

include "component" {
  path = find_in_parent_folders("component.hcl")
}
