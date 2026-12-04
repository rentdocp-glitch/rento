import type { Metadata } from "next";
import "./globals.css";
import { Toaster } from "@/components/ui/toaster";

export const metadata: Metadata = {
  title: "Doorstep Rent Agreement CRM",
  description: "Internal CRM for Doorstep Rent Agreement Service, Pune",
  manifest: "/manifest.json",
};

export default function RootLayout({ children }: LayoutProps<"/">) {
  return (
    <html lang="en" className="h-full antialiased">
      <body className="min-h-full flex flex-col bg-slate-50">
        {children}
        <Toaster />
      </body>
    </html>
  );
}
