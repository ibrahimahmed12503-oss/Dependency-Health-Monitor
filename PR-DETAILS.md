## Summary

This PR introduces two comprehensive smart contracts for the Dependency-Health-Monitor system: **vuln-scanner** and **update-planner**. These contracts work together to provide automated dependency monitoring and safe upgrade management on the Stacks blockchain.

## Changes

### New Contracts

#### 1. vuln-scanner.clar (245 lines)
A vulnerability scanning and tracking system for software dependencies.

**Features:**
- **Dependency Registration**: Track packages with version, license, and risk level
- **CVE Tracking**: Report and monitor Common Vulnerabilities and Exposures
- **Severity Classification**: 5-level system (none, low, medium, high, critical)
- **License Risk Assessment**: 4-level classification (safe, caution, risky, prohibited)
- **Scan History**: Maintain audit trail of all security scans
- **Vulnerability Counting**: Track total vulnerabilities per package
- **Patch Status Management**: Mark vulnerabilities as patched when resolved

**Key Functions:**
- `register-dependency`: Add new package to monitoring
- `report-vulnerability`: Document security issues with CVE IDs
- `perform-scan`: Execute security scan and record results
- `mark-vulnerability-patched`: Update CVE status
- `update-dependency-version`: Track version changes
- `deactivate-dependency`: Remove packages from active monitoring

#### 2. update-planner.clar (351 lines)
An intelligent update management system with canary deployment support.

**Features:**
- **Batch Management**: Group related updates for coordinated deployment
- **Canary Deployments**: Gradual rollout with traffic percentage control (max 10%)
- **Update Scheduling**: Time-based execution planning
- **Rollback Support**: Revert failed updates with reason tracking
- **Approval Workflow**: Multi-approver batch authorization
- **Status Tracking**: 6-state lifecycle (pending, in-progress, canary, completed, failed, rolled-back)
- **Success Rate Monitoring**: Track canary performance metrics

**Key Functions:**
- `create-batch`: Initialize new update batch with size limits
- `add-update-to-batch`: Add package updates to batch
- `deploy-canary`: Start gradual rollout with traffic control
- `execute-batch`: Begin scheduled update execution
- `complete-batch`: Finalize successful updates
- `rollback-update`: Revert failed deployments
- `approve-batch`: Add approval signatures

### Technical Implementation

**Data Structures:**
- Maps for efficient data storage and retrieval
- Composite keys for relationship tracking
- Counters for ID generation and statistics

**Safety Features:**
- Input validation on all public functions
- Status checks to prevent invalid state transitions
- Size limits to prevent resource exhaustion
- Principal-based authorization

**Code Quality:**
- Clean Clarity syntax with proper error handling
- Comprehensive error constants
- Private helper functions for validation
- Read-only functions for data access
- Well-documented with inline comments

## Testing

Both contracts pass `clarinet check` validation with valid syntax and proper data types.

Test scaffolding has been created:
- `tests/vuln-scanner.test.ts`
- `tests/update-planner.test.ts`

## Configuration

**Updated Files:**
- `Clarinet.toml`: Added contract configurations
- `package.json`: Development dependencies

## Use Cases

### Security Teams
Monitor dependencies continuously for new CVEs and license risks

### DevOps
Automate update planning with safe canary deployments

### Compliance
Track and audit all dependency changes for regulatory requirements

### Development Teams
Schedule coordinated updates across multiple packages

## Contract Interactions

These contracts are designed to work independently without cross-contract calls, following the requirement for no trait usage or inter-contract dependencies.

### Example Workflow

1. **Register** dependencies using vuln-scanner
2. **Scan** for vulnerabilities periodically
3. **Create** update batch in update-planner
4. **Add** necessary updates to batch
5. **Deploy** canary with limited traffic
6. **Monitor** success rate
7. **Execute** full batch or **rollback** if issues detected

## Metrics

- **vuln-scanner**: 245 lines, 8 public functions, 7 read-only functions
- **update-planner**: 351 lines, 9 public functions, 8 read-only functions
- **Total**: 596 lines of production Clarity code

## Security Considerations

- All vulnerability reports are immutable once recorded
- Update batches require proper authorization checks
- Canary deployments include automatic success tracking
- Rollback functionality preserves full audit trail
- License risk assessments use standardized levels

## Future Enhancements

Potential improvements for future iterations:
- Integration with external CVE databases
- Automated dependency graph analysis
- Advanced canary strategies (blue-green, A/B testing)
- Notification system for critical vulnerabilities
- Statistical analysis of update success rates

## Notes

- Contracts use `stacks-block-height` for timestamp tracking
- Line endings converted to LF for Clarinet compatibility
- No external dependencies or trait implementations
- All code follows Clarity best practices
