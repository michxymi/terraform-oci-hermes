# terraform-oci-hermes

Reusable Terraform module for provisioning a hardened, Always Free Oracle Cloud Infrastructure (OCI) environment to run the Hermes Agent.

## Language

**Module Consumer**:
A person or team that invokes this Terraform module to provision and administer a Hermes deployment in their OCI tenancy.
_Avoid_: Operator, customer, client

**Agent User**:
A person who interacts with the running Hermes Agent over a messaging gateway or CLI.
_Avoid_: End user, consumer

**Hermes Host**:
The private compute instance dedicated to running the Hermes Agent runtime.
_Avoid_: Server, box, node

**Data Volume**:
The persistent block volume attached to the Hermes Host that stores durable agent state independently of the host OS lifecycle.
_Avoid_: Disk, storage volume, extra disk

**Target Compartment**:
The caller-supplied OCI compartment that bounds all resources provisioned by the module.
_Avoid_: Project, workspace, tenancy

**Agent Secret**:
A sensitive runtime credential (such as an LLM API key or chat gateway token) stored in OCI Vault and fetched by the Hermes Host via its instance identity rather than placed in Terraform state or boot scripts.
_Avoid_: Env var, static key, config secret

**Tunnel Token**:
An out-of-band OCI Vault credential consumed solely by the host-side `cloudflared` tunnel daemon in `tmpfs` and explicitly excluded from the Hermes container environment; distinct from an Agent Secret and never accepted as a Terraform input.
_Avoid_: Cloudflare secret, API key, Agent Secret

**Module Release**:
An immutable, semantically versioned publication of the Terraform module that Module Consumers select through a version constraint.
_Avoid_: Build, snapshot, deployment
