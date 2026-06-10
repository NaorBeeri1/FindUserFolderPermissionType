

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
 
# --- Helper Function for Input ---
function Show-InputBox {
    param([string]$Title, [string]$Prompt)
    $form = New-Object Windows.Forms.Form
    $form.Text = $Title ; $form.Size = New-Object Drawing.Size(400,180)
    $form.StartPosition = "CenterScreen" ; $form.FormBorderStyle = "FixedDialog"
    $form.MaximizeBox = $false
    $label = New-Object Windows.Forms.Label ; $label.Text = $Prompt
    $label.Location = New-Object Drawing.Point(10,10) ; $label.Size = New-Object Drawing.Size(360,20)
    $form.Controls.Add($label)
    $textBox = New-Object Windows.Forms.TextBox ; $textBox.Location = New-Object Drawing.Point(10,40)
    $textBox.Size = New-Object Drawing.Size(360,20) ; $form.Controls.Add($textBox)
    $btnOk = New-Object Windows.Forms.Button ; $btnOk.Text = "OK"
    $btnOk.Location = New-Object Drawing.Point(290,80) ; $btnOk.DialogResult = [Windows.Forms.DialogResult]::OK
    $form.AcceptButton = $btnOk ; $form.Controls.Add($btnOk)
    if ($form.ShowDialog() -eq [Windows.Forms.DialogResult]::OK) { return $textBox.Text }
    return $null
}
 
# 1. Inputs
$folderPath = Show-InputBox -Title "Folder Selection" -Prompt "Paste the full folder address:"
if ([string]::IsNullOrWhiteSpace($folderPath)) { exit }
$userSearch = Show-InputBox -Title "User Selection" -Prompt "Enter Username, Email or Name:"
if ([string]::IsNullOrWhiteSpace($userSearch)) { exit }
 
# 2. Global Catalog Search
$dc = (Get-ADDomain).PDCEmulator
$properties = @("EmailAddress", "CanonicalName", "DisplayName", "SamAccountName", "ObjectSid")
 
# The debug logs confirmed this filter works
$ldapFilter = "(|(samAccountName=$userSearch)(mail=$userSearch)(anr=$userSearch)(displayName=$userSearch))"
$allUsers = Get-ADUser -LDAPFilter $ldapFilter -Properties $properties -Server "$($dc):3268"
 
if (-not $allUsers) {
    [Windows.Forms.MessageBox]::Show("User not found for: $userSearch", "Error", "OK", "Error") ; exit
}
 
$selectedUser = $null
# Check if we have more than 1 result
$userCount = ($allUsers | Measure-Object).Count

if ($userCount -gt 1) {
    $selectionForm = New-Object Windows.Forms.Form
    $selectionForm.Text = "Multiple Users Found" ; $selectionForm.Size = New-Object Drawing.Size(950,450)
    $selectionForm.StartPosition = "CenterScreen"
    $listBox = New-Object Windows.Forms.ListBox ; $listBox.Dock = "Fill"
    
    foreach ($u in $allUsers) {
        $subdomain = "Unknown"
        if ($u.CanonicalName -like "*/*") { $subdomain = ($u.CanonicalName -split "/")[1] }
        $itemText = "User: $($u.SamAccountName) | Name: $($u.DisplayName) | Mail: $($u.EmailAddress) | Subdomain: $subdomain"
        [void]$listBox.Items.Add($itemText)
    }
    $selectionForm.Controls.Add($listBox)
    $btnSelect = New-Object Windows.Forms.Button ; $btnSelect.Text = "Select User"
    $btnSelect.Dock = "Bottom" ; $btnSelect.DialogResult = [Windows.Forms.DialogResult]::OK
    $selectionForm.Controls.Add($btnSelect)
 
    if ($selectionForm.ShowDialog() -eq [Windows.Forms.DialogResult]::OK -and $listBox.SelectedIndex -ge 0) {
        $selectedUser = $allUsers[$listBox.SelectedIndex]
    } else { exit }
} else { 
    # Only one user found, select them automatically
    $selectedUser = $allUsers
}
 
# 3. Recursive Group Logic
try {
    $allRelevantSIDs = New-Object System.Collections.Generic.HashSet[string]
    $allRelevantSIDs.Add($selectedUser.SID.Value) | Out-Null
 
    function Get-NestedGroupsADSI {
        param([string]$dn)
        try {
            $entry = [ADSI]"GC://$($dc):3268/$dn"
            if ($entry.Properties.Contains("memberOf")) {
                foreach ($groupDN in $entry.Properties["memberOf"]) {
                    $groupEntry = [ADSI]"GC://$($dc):3268/$groupDN"
                    $sidBytes = $groupEntry.Properties["objectSid"][0]
                    $groupSID = (New-Object System.Security.Principal.SecurityIdentifier ($sidBytes), 0).Value
                    
                    if ($allRelevantSIDs.Add($groupSID)) {
                        Get-NestedGroupsADSI -dn $groupDN
                    }
                }
            }
        } catch { return }
    }
 
    Get-NestedGroupsADSI -dn $selectedUser.DistinguishedName
 
    # 4. Permission Engine
    $acl = Get-Acl $folderPath
    $effectivePermissions = @()
    $strength = @{"FullControl"=5; "Modify"=4; "ReadAndExecute"=3; "Write"=2; "Read"=1; "Synchronize"=0}
 
    foreach ($accessRule in $acl.Access) {
        try {
            $ruleSID = $accessRule.IdentityReference.Translate([System.Security.Principal.SecurityIdentifier]).Value
            if ($allRelevantSIDs.Contains($ruleSID)) {
                $rights = $accessRule.FileSystemRights.ToString() -split "," | ForEach-Object { $_.Trim() }
                foreach ($right in $rights) {
                    if ($strength.ContainsKey($right)) { $effectivePermissions += $right }
                }
            }
        } catch { continue }
    }
 
    # 5. Result Display
    if ($effectivePermissions.Count -gt 0) {
        $strongest = $effectivePermissions | Sort-Object { $strength[$_] } -Descending | Select-Object -First 1
        $msg = "User: $($selectedUser.DisplayName) ($($selectedUser.SamAccountName))`nFolder: $folderPath`n`nStrongest Permission: $strongest"
        [Windows.Forms.MessageBox]::Show($msg, "Permission Result", "OK", "Information")
    } else {
        [Windows.Forms.MessageBox]::Show("No permissions found for $($selectedUser.DisplayName).", "Result", "OK", "Warning")
    }
} catch {
    [Windows.Forms.MessageBox]::Show("Critical Error: $($_.Exception.Message)", "Error", "OK", "Error")
}

