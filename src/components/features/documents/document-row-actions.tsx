"use client";

import { useState, useTransition } from "react";
import { useRouter } from "next/navigation";
import { toast } from "sonner";
import { Button } from "@/components/ui/button";
import { Badge } from "@/components/ui/badge";
import {
  Select,
  SelectTrigger,
  SelectValue,
  SelectContent,
  SelectItem,
} from "@/components/ui/select";
import {
  deleteDocumentAction,
  getSignedDocumentUrlAction,
  updateVerificationAction,
} from "@/app/(app)/documents/actions";
import type { VerificationStatus } from "@/types/database";
import { Eye, Trash2 } from "lucide-react";

const VERIFICATION_BADGE_VARIANT: Record<VerificationStatus, "secondary" | "default" | "destructive"> = {
  pending: "secondary",
  verified: "default",
  rejected: "destructive",
};

export function DocumentVerificationSelect({
  documentId,
  status,
  canVerify,
}: {
  documentId: string;
  status: VerificationStatus;
  canVerify: boolean;
}) {
  const router = useRouter();
  const [pending, startTransition] = useTransition();

  if (!canVerify) {
    return (
      <Badge variant={VERIFICATION_BADGE_VARIANT[status]} className="capitalize">
        {status}
      </Badge>
    );
  }

  function onChange(value: string) {
    startTransition(async () => {
      const result = await updateVerificationAction(documentId, value as VerificationStatus);
      if (result?.error) {
        toast.error("Update fail hua: " + result.error);
        return;
      }
      router.refresh();
    });
  }

  return (
    <Select value={status} onValueChange={onChange} disabled={pending}>
      <SelectTrigger className="h-8 w-28 text-xs">
        <SelectValue />
      </SelectTrigger>
      <SelectContent>
        <SelectItem value="pending">Pending</SelectItem>
        <SelectItem value="verified">Verified</SelectItem>
        <SelectItem value="rejected">Rejected</SelectItem>
      </SelectContent>
    </Select>
  );
}

export function DocumentViewButton({ storagePath }: { storagePath: string }) {
  const [loading, setLoading] = useState(false);

  async function handleClick() {
    setLoading(true);
    const result = await getSignedDocumentUrlAction(storagePath);
    setLoading(false);
    if (result.error || !result.url) {
      toast.error(result.error || "Link generate nahi hua.");
      return;
    }
    window.open(result.url, "_blank", "noopener,noreferrer");
  }

  return (
    <Button variant="ghost" size="icon" className="h-8 w-8" onClick={handleClick} disabled={loading}>
      <Eye className="h-4 w-4" />
    </Button>
  );
}

export function DocumentDeleteButton({
  documentId,
  storagePath,
  canDelete,
}: {
  documentId: string;
  storagePath: string;
  canDelete: boolean;
}) {
  const router = useRouter();
  const [pending, startTransition] = useTransition();

  if (!canDelete) return null;

  function handleClick() {
    if (!window.confirm("Yeh document permanently delete ho jaayega. Sure?")) return;
    startTransition(async () => {
      const result = await deleteDocumentAction(documentId, storagePath);
      if (result?.error) {
        toast.error("Delete fail hua: " + result.error);
        return;
      }
      toast.success("Document delete ho gaya");
      router.refresh();
    });
  }

  return (
    <Button
      variant="ghost"
      size="icon"
      className="h-8 w-8 text-red-600 hover:bg-red-50 hover:text-red-700"
      onClick={handleClick}
      disabled={pending}
    >
      <Trash2 className="h-4 w-4" />
    </Button>
  );
}
