set here to (POSIX path of (path to me)) & "Contents/Resources/"
display dialog "Install DCTLsearch for this user?" & return & return & "The magnifying glass will appear next to the DCTL list the next time DaVinci Resolve Studio starts." with title "DCTLsearch" buttons {"Cancel", "Install"} default button "Install" cancel button "Cancel"
try
	do shell script quoted form of (here & "install.sh")
	display dialog "Installed. Restart DaVinci Resolve." & return & return & "To remove it: Applications > DCTLsearch Uninstaller." with title "DCTLsearch" buttons {"OK"} default button "OK"
on error message
	display dialog "Installation failed:" & return & message with title "DCTLsearch" buttons {"OK"} default button "OK" with icon stop
end try
