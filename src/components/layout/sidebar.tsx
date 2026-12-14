"use client";

import { useState } from "react";
import Link from "next/link";
import { usePathname } from "next/navigation";
import {
  LayoutDashboard,
  Users,
  Building2,
  Target,
  UserPlus,
  FileSignature,
  FolderLock,
  Wallet,
  ListChecks,
  UserCog,
  BarChart3,
  Settings,
  Menu,
  X,
  Network,
  Calculator,
} from "lucide-react";
import { cn } from "@/lib/utils";
import { logoutAction } from "@/app/login/actions";
import type { StaffRole } from "@/types/database";

const NAV = [
  { href: "/dashboard", label: "Dashboard", icon: LayoutDashboard, roles: null },
  { href: "/customers", label: "Customers", icon: Users, roles: null },
  { href: "/properties", label: "Properties", icon: Building2, roles: null },
  { href: "/leads", label: "Leads", icon: Target, roles: null },
  { href: "/acquisition", label: "Acquisition", icon: UserPlus, roles: null },
  { href: "/agreements", label: "Agreements", icon: FileSignature, roles: null },
  { href: "/documents", label: "Documents", icon: FolderLock, roles: null },
  {
    href: "/payments",
    label: "Payments",
    icon: Wallet,
    roles: ["super_admin", "manager", "accounts"] as StaffRole[],
  },
  { href: "/tasks", label: "Tasks", icon: ListChecks, roles: null },
  { href: "/lead-sources", label: "Lead Sources", icon: Network, roles: null },
  {
    href: "/staff",
    label: "Staff",
    icon: UserCog,
    roles: ["super_admin", "manager"] as StaffRole[],
  },
  { href: "/reports", label: "Reports", icon: BarChart3, roles: null },
  {
    href: "/settings",
    label: "Settings",
    icon: Settings,
    roles: ["super_admin"] as StaffRole[],
  },
  { href: "/fee-calculator", label: "Fee Calculator", icon: Calculator, roles: null },
] as const;

function NavLinks({
  role,
  pathname,
  onNavigate,
}: {
  role: StaffRole;
  pathname: string;
  onNavigate?: () => void;
}) {
  return (
    <nav className="flex-1 overflow-y-auto px-2 py-3">
      {NAV.filter((item) => !item.roles || item.roles.includes(role)).map((item) => {
        const Icon = item.icon;
        const active = pathname === item.href || pathname.startsWith(item.href + "/");
        return (
          <Link
            key={item.href}
            href={item.href}
            onClick={onNavigate}
            className={cn(
              "flex items-center gap-2.5 rounded-md px-3 py-2 text-sm font-medium transition-colors",
              active ? "bg-blue-50 text-blue-700" : "text-gray-600 hover:bg-gray-100"
            )}
          >
            <Icon className="h-4 w-4" />
            {item.label}
          </Link>
        );
      })}
    </nav>
  );
}

function AccountFooter({ fullName, role }: { fullName: string; role: StaffRole }) {
  return (
    <div className="border-t border-gray-200 p-3">
      <p className="truncate px-1 text-xs text-gray-500">{fullName}</p>
      <p className="px-1 text-xs capitalize text-gray-400">{role.replace("_", " ")}</p>
      <form action={logoutAction}>
        <button
          type="submit"
          className="mt-2 w-full rounded-md px-3 py-1.5 text-left text-xs font-medium text-red-600 hover:bg-red-50"
        >
          Logout
        </button>
      </form>
    </div>
  );
}

export function Sidebar({
  role,
  fullName,
}: {
  role: StaffRole;
  fullName: string;
}) {
  const pathname = usePathname();
  const [open, setOpen] = useState(false);

  return (
    <>
      {/* Mobile top bar — visible below md, pushes page content down in normal flow */}
      <div className="flex h-14 shrink-0 items-center justify-between border-b border-gray-200 bg-white px-4 md:hidden">
        <button
          type="button"
          onClick={() => setOpen(true)}
          aria-label="Open menu"
          className="-ml-1 rounded-md p-2 text-gray-600 hover:bg-gray-100"
        >
          <Menu className="h-5 w-5" />
        </button>
        <div className="text-center">
          <p className="text-sm font-semibold leading-tight">RENTO CRM</p>
        </div>
        <div className="w-9" />
      </div>

      {/* Mobile drawer + backdrop */}
      {open && (
        <div className="fixed inset-0 z-40 md:hidden">
          <div
            className="absolute inset-0 bg-black/40"
            onClick={() => setOpen(false)}
            aria-hidden="true"
          />
          <aside className="absolute left-0 top-0 flex h-full w-64 max-w-[80%] flex-col bg-white shadow-xl">
            <div className="flex items-center justify-between border-b border-gray-200 px-4 py-4">
              <div>
                <p className="text-sm font-semibold leading-tight">RENTO CRM</p>
                <p className="text-xs text-gray-500">Smart Rent Agreement Management</p>
              </div>
              <button
                type="button"
                onClick={() => setOpen(false)}
                aria-label="Close menu"
                className="rounded-md p-1.5 text-gray-500 hover:bg-gray-100"
              >
                <X className="h-4 w-4" />
              </button>
            </div>
            <NavLinks role={role} pathname={pathname} onNavigate={() => setOpen(false)} />
            <AccountFooter fullName={fullName} role={role} />
          </aside>
        </div>
      )}

      {/* Desktop sidebar — always visible, md and up */}
      <aside className="hidden h-screen w-60 shrink-0 flex-col border-r border-gray-200 bg-white md:flex">
        <div className="border-b border-gray-200 px-4 py-4">
          <p className="text-sm font-semibold leading-tight">RENTO CRM</p>
          <p className="text-xs text-gray-500">Smart Rent Agreement Management</p>
        </div>
        <NavLinks role={role} pathname={pathname} />
        <AccountFooter fullName={fullName} role={role} />
      </aside>
    </>
  );
}
