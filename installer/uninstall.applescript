set here to (POSIX path of (path to me)) & "Contents/Resources/"
display dialog "Remove DCTLsearch from this Mac?" & return & return & "Your DCTLs are not touched." with title "DCTLsearch" buttons {"Cancel", "Remove"} default button "Cancel" cancel button "Cancel"
try
	do shell script quoted form of (here & "uninstall.sh")
	display dialog "Removed. If Resolve is open, the magnifying glass goes away at its next start." with title "DCTLsearch" buttons {"OK"} default button "OK"
on error message
	display dialog "Removal failed:" & return & message with title "DCTLsearch" buttons {"OK"} default button "OK" with icon stop
end try
