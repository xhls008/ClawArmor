# Contributing to ClawArmor

Thank you for your interest in improving OpenClaw security!

## How to Contribute

### Report Security Issues

Use the [Security Issue template](.github/ISSUE_TEMPLATE/security-issue.md) to report:
- New CVEs or vulnerabilities
- Hardening guide improvements
- Malicious Skill discoveries
- Incident reports

### Submit Improvements

1. Fork the repository
2. Create a feature branch: `git checkout -b feature/your-improvement`
3. Make your changes
4. Test scripts: `bash scripts/audit.sh --deep`
5. Commit: `git commit -m "feat: your improvement"`
6. Push: `git push origin feature/your-improvement`
7. Open a Pull Request

### What We're Looking For

- **New hardening techniques** backed by research or real-world incidents
- **Configuration templates** for specific deployment scenarios
- **Detection patterns** for the skill scanner
- **Translations** to make the guide accessible to more users
- **Automation improvements** to the hardening and audit scripts

### Guidelines

- Reference sources (CVEs, security advisories, blog posts) for all claims
- Test all scripts on a clean environment before submitting
- Keep the guide actionable and practical
- Use clear language (avoid unnecessary jargon)

## Code of Conduct

Be respectful, constructive, and responsible. This project deals with security—always act ethically and within legal boundaries.

## License

By contributing, you agree that your contributions will be licensed under the MIT License.
