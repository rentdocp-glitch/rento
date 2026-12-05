import { Card, CardContent } from "@/components/ui/card";
import { Settings as SettingsIcon } from "lucide-react";

export default function SettingsPage() {
  return (
    <div className="flex flex-col gap-4">
      <div>
        <h1 className="text-xl font-semibold">Settings</h1>
        <p className="text-sm text-gray-500">Business aur account settings.</p>
      </div>

      <Card>
        <CardContent className="flex flex-col items-center gap-2 p-10 text-center">
          <SettingsIcon className="h-8 w-8 text-gray-300" />
          <p className="font-medium text-gray-700">Settings jald aayenge</p>
          <p className="max-w-sm text-sm text-gray-500">
            Business profile, WhatsApp templates aur other preferences yahan manage ho sakenge.
            Staff logins abhi <strong>Staff</strong> section se manage karein.
          </p>
        </CardContent>
      </Card>
    </div>
  );
}
