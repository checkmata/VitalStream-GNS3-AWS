output "vpn_connection_id" {
  description = "Use this ID to download the customer gateway configuration in AWS."
  value       = aws_vpn_connection.hospital.id
}

output "probe_private_ip" {
  description = "ICMP destination from the GNS3 test host."
  value       = aws_instance.probe.private_ip
}
output "telemetry_network" {
  value = {
    VpcId          = aws_vpc.lab.id
    PrivateSubnetA = aws_subnet.probe.id
    PrivateSubnetB = aws_subnet.telemetry.id
  }
}
