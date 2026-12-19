output "detector_id" {
  description = "ID del detector de GuardDuty"
  value       = aws_guardduty_detector.this.id
}
