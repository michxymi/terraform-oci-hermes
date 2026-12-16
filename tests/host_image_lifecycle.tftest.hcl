mock_provider "oci" {
  mock_data "oci_core_services" {
    defaults = {
      services = [
        {
          id          = "ocid1.service.oc1.phx.mockall"
          cidr_block  = "all-phx-services-in-oracle-services-network"
          name        = "All PHX Services In Oracle Services Network"
          description = "All PHX Services In Oracle Services Network"
        }
      ]
    }
  }

  mock_data "oci_core_subnet" {
    defaults = {
      id         = "ocid1.subnet.oc1.phx.existing"
      cidr_block = "10.20.1.0/24"
      vcn_id     = "ocid1.vcn.oc1.phx.existing"
    }
  }

  mock_data "oci_identity_availability_domains" {
    defaults = {
      availability_domains = [
        {
          id             = "ocid1.availabilitydomain.oc1..mockad1"
          name           = "AbCd:US-PHOENIX-1-AD-1"
          compartment_id = "ocid1.compartment.oc1..mockcompartment"
        }
      ]
    }
  }

  mock_data "oci_core_images" {
    defaults = {
      images = [
        {
          id                       = "ocid1.image.oc1.phx.mockol9arm"
          display_name             = "Oracle-Linux-9.5-aarch64-2025.01.01-0"
          operating_system         = "Oracle Linux"
          operating_system_version = "9"
        }
      ]
    }
  }

  mock_resource "oci_core_instance" {
    defaults = {
      private_ip = "10.0.1.10"
    }
  }

  mock_resource "oci_bastion_bastion" {
    defaults = {
      id = "ocid1.bastion.oc1.phx.mockmanaged"
    }
  }

  mock_resource "oci_core_volume" {
    defaults = {
      kms_key_id = null
    }
  }
}

variables {
  compartment_ocid                     = "ocid1.compartment.oc1..mockcompartment"
  tenancy_ocid                         = "ocid1.tenancy.oc1..mocktenancy"
  bastion_client_cidr_block_allow_list = ["203.0.113.10/32"]
  hermes_image                         = "docker.io/nousresearch/hermes-agent:v1.0.0"
}

run "host_image_lifecycle_initial_unpinned_apply" {
  command = apply

  assert {
    condition     = length(data.oci_core_images.oracle_linux_9) == 1
    error_message = "Initial unpinned apply must query the latest Oracle Linux 9 ARM64 platform image."
  }

  assert {
    condition = (
      oci_core_instance.hermes.source_details[0].source_id == "ocid1.image.oc1.phx.mockol9arm" &&
      output.instance_image_id == "ocid1.image.oc1.phx.mockol9arm"
    )
    error_message = "Initial unpinned apply must boot the Hermes Host from the resolved Oracle Linux 9 ARM64 image and export it via instance_image_id."
  }
}

run "host_image_lifecycle_ignores_upstream_image_drift" {
  command = apply

  variables {
    freeform_tags = {
      update = "routine"
    }
  }

  override_data {
    target = data.oci_core_images.oracle_linux_9
    values = {
      images = [
        {
          id                       = "ocid1.image.oc1.phx.mockol9arm_newer"
          display_name             = "Oracle-Linux-9.6-aarch64-2025.06.01-0"
          operating_system         = "Oracle Linux"
          operating_system_version = "9"
        }
      ]
    }
  }

  assert {
    condition     = data.oci_core_images.oracle_linux_9[0].images[0].id == "ocid1.image.oc1.phx.mockol9arm_newer"
    error_message = "Test setup must return a newer Oracle Linux 9 ARM64 image OCID from oci_core_images."
  }

  assert {
    condition = (
      oci_core_instance.hermes.source_details[0].source_id == "ocid1.image.oc1.phx.mockol9arm" &&
      output.instance_image_id == "ocid1.image.oc1.phx.mockol9arm" &&
      output.instance_id == run.host_image_lifecycle_initial_unpinned_apply.instance_id
    )
    error_message = "Routine apply after Oracle publishes a newer OL9 platform image must leave the running Hermes Host untouched when host_image_id is null."
  }

  assert {
    condition     = oci_core_instance.hermes.freeform_tags["update"] == "routine"
    error_message = "Routine non-image updates (such as freeform_tags) must still apply cleanly without replacing the Hermes Host."
  }
}

run "host_image_lifecycle_explicit_pin_null_to_a_replaces_and_skips_lookup" {
  command = apply

  variables {
    host_image_id = "ocid1.image.oc1.phx.mockpinned"
  }

  assert {
    condition     = length(data.oci_core_images.oracle_linux_9) == 0
    error_message = "Platform image lookup must be skipped (count == 0) when host_image_id is explicitly set."
  }

  assert {
    condition = (
      oci_core_instance.hermes.source_details[0].source_id == "ocid1.image.oc1.phx.mockpinned" &&
      output.instance_image_id == "ocid1.image.oc1.phx.mockpinned" &&
      output.instance_id != run.host_image_lifecycle_ignores_upstream_image_drift.instance_id
    )
    error_message = "Transitioning host_image_id from null to an explicit OCID must replace the Hermes Host onto the pinned image and export it via instance_image_id."
  }
}

run "host_image_lifecycle_pin_transition_a_to_b" {
  command = apply

  variables {
    host_image_id = "ocid1.image.oc1.phx.mockpinned_b"
  }

  assert {
    condition     = length(data.oci_core_images.oracle_linux_9) == 0
    error_message = "Platform image lookup must remain skipped (count == 0) when transitioning between explicit host_image_id pins."
  }

  assert {
    condition = (
      oci_core_instance.hermes.source_details[0].source_id == "ocid1.image.oc1.phx.mockpinned_b" &&
      output.instance_image_id == "ocid1.image.oc1.phx.mockpinned_b" &&
      output.instance_id != run.host_image_lifecycle_explicit_pin_null_to_a_replaces_and_skips_lookup.instance_id
    )
    error_message = "Transitioning host_image_id from pin A to pin B must declaratively replace the Hermes Host onto image B."
  }
}

run "host_image_lifecycle_unchanged_pin_does_not_replace" {
  command = apply

  variables {
    host_image_id = "ocid1.image.oc1.phx.mockpinned_b"
    freeform_tags = {
      update = "pinned-routine"
    }
  }

  assert {
    condition = (
      length(data.oci_core_images.oracle_linux_9) == 0 &&
      oci_core_instance.hermes.source_details[0].source_id == "ocid1.image.oc1.phx.mockpinned_b" &&
      output.instance_image_id == "ocid1.image.oc1.phx.mockpinned_b" &&
      output.instance_id == run.host_image_lifecycle_pin_transition_a_to_b.instance_id &&
      oci_core_instance.hermes.freeform_tags["update"] == "pinned-routine"
    )
    error_message = "Keeping host_image_id unchanged must not replace the Hermes Host during routine updates."
  }
}

run "host_image_lifecycle_unpin_b_to_null_replaces_onto_latest" {
  command = apply

  override_data {
    target = data.oci_core_images.oracle_linux_9
    values = {
      images = [
        {
          id                       = "ocid1.image.oc1.phx.mockol9arm_newer"
          display_name             = "Oracle-Linux-9.6-aarch64-2025.06.01-0"
          operating_system         = "Oracle Linux"
          operating_system_version = "9"
        }
      ]
    }
  }

  assert {
    condition     = length(data.oci_core_images.oracle_linux_9) == 1
    error_message = "Transitioning host_image_id back to null must re-enable the Oracle Linux 9 ARM64 platform image lookup."
  }

  assert {
    condition = (
      oci_core_instance.hermes.source_details[0].source_id == "ocid1.image.oc1.phx.mockol9arm_newer" &&
      output.instance_image_id == "ocid1.image.oc1.phx.mockol9arm_newer" &&
      output.instance_id != run.host_image_lifecycle_unchanged_pin_does_not_replace.instance_id
    )
    error_message = "Transitioning host_image_id from an explicit pin back to null must declaratively replace the Hermes Host onto the latest platform image."
  }
}

run "host_image_lifecycle_sibling_boot_attributes_remain_tracked" {
  command = apply

  variables {
    boot_volume_size_in_gbs = 65
    kms_key_id              = "ocid1.key.oc1.phx.mockcmk_boot"
  }

  assert {
    condition = (
      oci_core_instance.hermes.source_details[0].boot_volume_size_in_gbs == "65" &&
      oci_core_instance.hermes.source_details[0].kms_key_id == "ocid1.key.oc1.phx.mockcmk_boot"
    )
    error_message = "Sibling source_details attributes (boot_volume_size_in_gbs and kms_key_id) must remain tracked normally despite ignore_changes on source_id."
  }
}
