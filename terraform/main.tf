terraform {
  required_providers {
    oci = {
      source  = "oracle/oci"
      version = "~> 5.0"
    }
  }
}

provider "oci" {
  region = var.region
}

# Get availability domains
data "oci_identity_availability_domains" "ads" {
  compartment_id = var.compartment_id
}

# Create VCN
resource "oci_core_vcn" "freshrss_vcn" {
  compartment_id = var.compartment_id
  display_name   = "freshrss-vcn"
  cidr_block     = "10.0.0.0/16"
}

# Create Internet Gateway
resource "oci_core_internet_gateway" "freshrss_igw" {
  compartment_id = var.compartment_id
  vcn_id         = oci_core_vcn.freshrss_vcn.id
  display_name   = "freshrss-igw"
}

# Create Route Table
resource "oci_core_route_table" "freshrss_rt" {
  compartment_id = var.compartment_id
  vcn_id         = oci_core_vcn.freshrss_vcn.id
  display_name   = "freshrss-rt"

  route_rules {
    destination       = "0.0.0.0/0"
    network_entity_id = oci_core_internet_gateway.freshrss_igw.id
  }
}

# Create Security List
resource "oci_core_security_list" "freshrss_sl" {
  compartment_id = var.compartment_id
  vcn_id         = oci_core_vcn.freshrss_vcn.id
  display_name   = "freshrss-sl"

  egress_security_rules {
    protocol    = "all"
    destination = "0.0.0.0/0"
  }

  ingress_security_rules {
    protocol = "6"
    source   = "0.0.0.0/0"

    tcp_options {
      min = 22
      max = 22
    }
  }

  ingress_security_rules {
    protocol = "6"
    source   = "0.0.0.0/0"

    tcp_options {
      min = 80
      max = 80
    }
  }

  ingress_security_rules {
    protocol = "6"
    source   = "0.0.0.0/0"

    tcp_options {
      min = 443
      max = 443
    }
  }
}

# Create Subnet
resource "oci_core_subnet" "freshrss_subnet" {
  compartment_id      = var.compartment_id
  vcn_id              = oci_core_vcn.freshrss_vcn.id
  cidr_block          = "10.0.1.0/24"
  display_name        = "freshrss-subnet"
  route_table_id      = oci_core_route_table.freshrss_rt.id
  security_list_ids   = [oci_core_security_list.freshrss_sl.id]
  availability_domain = data.oci_identity_availability_domains.ads.availability_domains[0].name
}

# Get latest Ubuntu image
data "oci_core_images" "ubuntu_images" {
  compartment_id   = var.compartment_id
  operating_system = "Canonical Ubuntu"
  shape            = "VM.Standard.A1.Flex"
  
  filter {
    name   = "display_name"
    values = [".*22\\.04.*"]
    regex  = true
  }
}

# Create Compute Instance
resource "oci_core_instance" "freshrss_instance" {
  compartment_id      = var.compartment_id
  availability_domain = data.oci_identity_availability_domains.ads.availability_domains[0].name
  display_name        = "freshrss-server"
  shape               = "VM.Standard.A1.Flex"

  shape_config {
    ocpus         = 1
    memory_in_gbs = 6
  }

  create_vnic_details {
    subnet_id        = oci_core_subnet.freshrss_subnet.id
    display_name     = "freshrss-vnic"
    assign_public_ip = true
  }

  source_details {
    source_type = "image"
    source_id   = data.oci_core_images.ubuntu_images.images[0].id
    boot_volume_size_in_gbs = 50
  }

  metadata = {
    ssh_authorized_keys = var.ssh_public_key
  }
}

# Create Block Volume
resource "oci_core_volume" "freshrss_data" {
  compartment_id      = var.compartment_id
  availability_domain = data.oci_identity_availability_domains.ads.availability_domains[0].name
  display_name        = "freshrss-data"
  size_in_gbs         = 50
}

# Attach Block Volume
resource "oci_core_volume_attachment" "freshrss_data_attachment" {
  attachment_type = "iscsi"
  instance_id     = oci_core_instance.freshrss_instance.id
  volume_id       = oci_core_volume.freshrss_data.id
}