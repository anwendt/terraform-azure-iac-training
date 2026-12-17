# Values for the demo environment.
# Change a "message", open a pull request and watch it travel through the pipeline.
prefix      = "iacdemo"
environment = "demo"
location    = "westeurope"

# One entry per website. The key ("web") is part of the storage account name
# and of the module address module.website["web"].
websites = {
  web = {
    message = "!!! Hallo IaC Demo !!!"
  }
  team = {
    message = "Hello from the platform team!"
  }
}

tags = {
  owner = "anwendt"
}
