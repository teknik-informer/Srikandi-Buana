"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import { CheckCircle2, CloudUpload, LoaderCircle, XCircle } from "lucide-react";

interface FileUploadFieldProps {
  name: string;
  label?: string;
  required?: boolean;
  scopeKind?: "self" | "field" | "organization";
  category?: string;
  accept?: string;
  refreshOnSuccess?: boolean;
  onUploaded?: (assetId: string) => void;
}

export function FileUploadField({
  name,
  label = "Pilih berkas",
  required = false,
  scopeKind = "organization",
  category = "document",
  accept = ".pdf,.jpg,.jpeg,.png,.webp,.docx,.xlsx,.pptx,.mp4",
  refreshOnSuccess = false,
  onUploaded,
}: FileUploadFieldProps) {
  const router = useRouter();
  const [assetId, setAssetId] = useState("");
  const [selectedFile, setSelectedFile] = useState<File | null>(null);
  const [uploadId, setUploadId] = useState("");
  const [retryStorageKey, setRetryStorageKey] = useState("");
  const [state, setState] = useState<"idle" | "uploading" | "success" | "error">("idle");
  const [message, setMessage] = useState("");

  async function uploadFile(file: File, requestId: string, storageKey: string) {
    setAssetId("");
    setMessage("");
    setState("uploading");
    const form = new FormData();
    form.set("file", file);
    form.set("upload_id", requestId);
    form.set("scope_kind", scopeKind);
    form.set("category", category);
    try {
      const readinessResponse = await fetch("/api/files", { method: "GET", cache: "no-store" });
      const readiness = await readinessResponse.json() as { ready?: boolean; error?: string };
      if (!readinessResponse.ok || readiness.ready !== true) {
        throw new Error(readiness.error || "Layanan penyimpanan belum siap.");
      }

      const response = await fetch("/api/files", { method: "POST", body: form, cache: "no-store" });
      const payload = await response.json() as { id?: string; error?: string; message?: string };
      if (!response.ok || !payload.id) throw new Error(payload.error || "Unggahan gagal.");
      setAssetId(payload.id);
      onUploaded?.(payload.id);
      setState("success");
      setMessage(payload.message || "Berkas berhasil diunggah.");
      try { window.sessionStorage.removeItem(storageKey); } catch { /* Retry remains available through in-memory state. */ }
      if (refreshOnSuccess) router.refresh();
    } catch (error) {
      setState("error");
      setMessage(error instanceof Error ? error.message : "Unggahan gagal.");
    }
  }

  async function handleChange(file?: File) {
    setAssetId("");
    setMessage("");
    if (!file) {
      setSelectedFile(null);
      setUploadId("");
      setRetryStorageKey("");
      setState("idle");
      return;
    }

    setSelectedFile(file);
    const fingerprint = [scopeKind, name, category, file.name, file.size, file.lastModified, file.type].join(":");
    const storageKey = "srikandi:file-upload:" + encodeURIComponent(fingerprint);
    let requestId = "";
    try { requestId = window.sessionStorage.getItem(storageKey) ?? ""; } catch { /* Use a fresh in-memory request key. */ }
    if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(requestId)) {
      requestId = crypto.randomUUID();
      try { window.sessionStorage.setItem(storageKey, requestId); } catch { /* In-memory retry still uses the same key. */ }
    }
    setUploadId(requestId);
    setRetryStorageKey(storageKey);
    await uploadFile(file, requestId, storageKey);
  }

  return (
    <div className="space-y-1.5">
      <label className="block text-[11.5px] font-semibold text-ink2">{label}</label>
      <input
        type="file"
        accept={accept}
        required={required}
        disabled={state === "uploading"}
        onChange={(event) => void handleChange(event.target.files?.[0])}
        className="sb-input !h-auto py-2 text-[10.5px]"
      />
      <input type="hidden" name={name} value={assetId} />
      {state === "uploading" ? (
        <p className="flex items-center gap-1.5 text-[10px] text-muted"><LoaderCircle size={12} className="animate-spin" /> Mengunggah ke penyimpanan aman…</p>
      ) : null}
      {state === "success" ? (
        <p className="flex items-center gap-1.5 text-[10px] text-emerald-700"><CheckCircle2 size={12} /> {message}</p>
      ) : null}
      {state === "error" ? (
        <div className="flex flex-wrap items-center gap-2 text-[10px] text-rose-700">
          <p className="flex items-center gap-1.5"><XCircle size={12} /> {message}</p>
          {selectedFile && uploadId ? (
            <button
              type="button"
              disabled={state === "uploading"}
              onClick={() => void uploadFile(selectedFile, uploadId, retryStorageKey)}
              className="sb-btn sb-btn-outline !h-7 !px-2 text-[10px]"
            >
              <CloudUpload size={12} /> Coba lagi
            </button>
          ) : null}
        </div>
      ) : null}
      <p className="text-[10px] text-muted2">Maksimal 3 MiB · PDF, gambar, Office, atau MP4 · disimpan privat di Cloudinary. Bila koneksi terputus, gunakan Coba lagi agar pencatatan dilanjutkan tanpa mengunggah berkas kedua.</p>
    </div>
  );
}
