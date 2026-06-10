# Find User Folder Permission Type

An advanced, recursive NTFS permissions auditing utility written in PowerShell using Windows Forms and low-level ADSI acceleration. 

The application evaluates an individual user's effective access token rights over a specific local or network directory by calculating nested security group memberships across an entire Active Directory domain infrastructure.

## Features
* **Global Catalog Acceleration Matrix:** Targets primary PDC emulators via Global Catalog port assignments (`3268`) to query cross-domain attributes at lightning speed.
* **Ambiguous Name Resolution (ANR):** Implements broad-spectrum search logic capable of processing usernames, display names, emails, or raw string snippets seamlessly.
* **Multi-Identity Collision Handler:** Spawns a dedicated Windows Forms listing window providing full account metadata (SamAccountName, Name, Email, Subdomain location) if multiple target users match the query.
* **Recursive ADSI Group Token Expansion:** Leverages fast Directory Services pointer mapping (`[ADSI]`) to look up parent `memberOf` lines recursively, compiling a complete, unique collection of inherited Security Identifiers (SIDs) into a .NET `HashSet`.
* **NTFS Effective Rights Evaluation Engine:** Parses local Access Control Lists (ACL), maps identity translation markers against the target user's collected group tokens, and runs a descending weight calculation to isolate the absolute single strongest access right.

## Prerequisites
* **Windows OS** with PowerShell 5.1+
* **RSAT Active Directory Tools** installed (`ActiveDirectory` module).
* **System.Windows.Forms** and **System.Drawing** Assemblies.

## Usage
1. Execute the script from an elevated administrative console session.
2. Paste the target folder path in the initial prompt window.
3. Supply a user identifier parameter token string.
4. If a prompt collision occurs, select your preferred target from the multi-user menu list.
5. Review the resulting dialog box presenting the computed absolute maximum file-tree permission type.
