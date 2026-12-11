/// Android bytecode source for the download button. It is assembled in the
/// DEX partition with room for the references and needs no SDK at runtime.
enum VKVideoDownloadPayload {
    static let smali = #"""
    .class public final Lorg/redgreenbox/vkpatch/injected/VideoDownload;
    .super Ljava/lang/Object;

    # interfaces
    .implements Landroid/view/View$OnClickListener;
    .implements Landroid/content/DialogInterface$OnClickListener;


    # static fields
    .field private static final TAG:Ljava/lang/String; = "org.redgreenbox.vkpatch.download"


    # instance fields
    .field private final context:Landroid/content/Context;

    .field private final fragment:Lcom/vk/video/ui/discovery/minimizable/VideoMinimizableDiscoveryFragment;

    .field private final labels:Ljava/util/ArrayList;
        .annotation system Ldalvik/annotation/Signature;
            value = {
                "Ljava/util/ArrayList<",
                "Ljava/lang/CharSequence;",
                ">;"
            }
        .end annotation
    .end field

    .field private final urls:Ljava/util/ArrayList;
        .annotation system Ldalvik/annotation/Signature;
            value = {
                "Ljava/util/ArrayList<",
                "Landroid/net/Uri;",
                ">;"
            }
        .end annotation
    .end field


    # direct methods
    .method private constructor <init>(Lcom/vk/video/ui/discovery/minimizable/VideoMinimizableDiscoveryFragment;Landroid/content/Context;Ljava/util/ArrayList;Ljava/util/ArrayList;)V
        .locals 0
        .annotation system Ldalvik/annotation/Signature;
            value = {
                "(",
                "Lcom/vk/video/ui/discovery/minimizable/VideoMinimizableDiscoveryFragment;",
                "Landroid/content/Context;",
                "Ljava/util/ArrayList<",
                "Ljava/lang/CharSequence;",
                ">;",
                "Ljava/util/ArrayList<",
                "Landroid/net/Uri;",
                ">;)V"
            }
        .end annotation

        invoke-direct {p0}, Ljava/lang/Object;-><init>()V

        iput-object p1, p0, Lorg/redgreenbox/vkpatch/injected/VideoDownload;->fragment:Lcom/vk/video/ui/discovery/minimizable/VideoMinimizableDiscoveryFragment;

        iput-object p2, p0, Lorg/redgreenbox/vkpatch/injected/VideoDownload;->context:Landroid/content/Context;

        iput-object p3, p0, Lorg/redgreenbox/vkpatch/injected/VideoDownload;->labels:Ljava/util/ArrayList;

        iput-object p4, p0, Lorg/redgreenbox/vkpatch/injected/VideoDownload;->urls:Ljava/util/ArrayList;

        return-void
    .end method

    .method public static attach(Lcom/vk/video/ui/discovery/minimizable/VideoMinimizableDiscoveryFragment;Landroid/view/View;)V
        .locals 6

        # Related content frame below the player. Reserve space above its original children.
        const v0, 0x7f0b0f4f

        invoke-virtual {p1, v0}, Landroid/view/View;->findViewById(I)Landroid/view/View;

        move-result-object p1

        instance-of v0, p1, Landroid/widget/FrameLayout;

        if-eqz v0, :cond_90

        const-string v0, "org.redgreenbox.vkpatch.download"

        invoke-virtual {p1, v0}, Landroid/view/View;->findViewWithTag(Ljava/lang/Object;)Landroid/view/View;

        move-result-object v1

        if-eqz v1, :cond_15

        goto/16 :goto_90

        :cond_15
        check-cast p1, Landroid/widget/FrameLayout;

        const v1, 0x7f0b05c9

        invoke-virtual {p1, v1}, Landroid/widget/FrameLayout;->findViewById(I)Landroid/view/View;

        move-result-object v1

        if-eqz v1, :cond_90

        invoke-virtual {v1}, Landroid/view/View;->getParent()Landroid/view/ViewParent;

        move-result-object v1

        if-eq v1, p1, :cond_27

        goto :goto_90

        :cond_27
        invoke-virtual {p1}, Landroid/widget/FrameLayout;->getChildCount()I

        move-result v1

        const/4 v2, 0x0

        move v3, v2

        :goto_2d
        if-ge v3, v1, :cond_3f

        invoke-virtual {p1, v3}, Landroid/widget/FrameLayout;->getChildAt(I)Landroid/view/View;

        move-result-object v4

        invoke-virtual {v4}, Landroid/view/View;->getLayoutParams()Landroid/view/ViewGroup$LayoutParams;

        move-result-object v4

        instance-of v4, v4, Landroid/widget/FrameLayout$LayoutParams;

        if-nez v4, :cond_3c

        return-void

        :cond_3c
        add-int/lit8 v3, v3, 0x1

        goto :goto_2d

        :cond_3f
        invoke-virtual {p1}, Landroid/widget/FrameLayout;->getContext()Landroid/content/Context;

        move-result-object v3

        new-instance v4, Landroid/widget/Button;

        invoke-direct {v4, v3}, Landroid/widget/Button;-><init>(Landroid/content/Context;)V

        invoke-virtual {v4, v2}, Landroid/widget/Button;->setAllCaps(Z)V

        const-string v5, "\u0421\u043a\u0430\u0447\u0430\u0442\u044c MP4"

        invoke-virtual {v4, v5}, Landroid/widget/Button;->setText(Ljava/lang/CharSequence;)V

        invoke-virtual {v4, v0}, Landroid/widget/Button;->setTag(Ljava/lang/Object;)V

        new-instance v0, Lorg/redgreenbox/vkpatch/injected/VideoDownload;

        const/4 v5, 0x0

        invoke-direct {v0, p0, v3, v5, v5}, Lorg/redgreenbox/vkpatch/injected/VideoDownload;-><init>(Lcom/vk/video/ui/discovery/minimizable/VideoMinimizableDiscoveryFragment;Landroid/content/Context;Ljava/util/ArrayList;Ljava/util/ArrayList;)V

        invoke-virtual {v4, v0}, Landroid/widget/Button;->setOnClickListener(Landroid/view/View$OnClickListener;)V

        invoke-virtual {v3}, Landroid/content/Context;->getResources()Landroid/content/res/Resources;

        move-result-object p0

        invoke-virtual {p0}, Landroid/content/res/Resources;->getDisplayMetrics()Landroid/util/DisplayMetrics;

        move-result-object p0

        iget p0, p0, Landroid/util/DisplayMetrics;->density:F

        const/high16 v0, 0x42400000    # 48.0f

        mul-float/2addr p0, v0

        invoke-static {p0}, Ljava/lang/Math;->round(F)I

        move-result p0

        new-instance v0, Landroid/widget/FrameLayout$LayoutParams;

        const/4 v3, -0x2

        const v5, 0x800033

        invoke-direct {v0, v3, p0, v5}, Landroid/widget/FrameLayout$LayoutParams;-><init>(III)V

        invoke-virtual {p1, v4, v0}, Landroid/widget/FrameLayout;->addView(Landroid/view/View;Landroid/view/ViewGroup$LayoutParams;)V

        :goto_79
        if-ge v2, v1, :cond_90

        invoke-virtual {p1, v2}, Landroid/widget/FrameLayout;->getChildAt(I)Landroid/view/View;

        move-result-object v0

        invoke-virtual {v0}, Landroid/view/View;->getLayoutParams()Landroid/view/ViewGroup$LayoutParams;

        move-result-object v3

        check-cast v3, Landroid/widget/FrameLayout$LayoutParams;

        iget v4, v3, Landroid/widget/FrameLayout$LayoutParams;->topMargin:I

        add-int/2addr v4, p0

        iput v4, v3, Landroid/widget/FrameLayout$LayoutParams;->topMargin:I

        invoke-virtual {v0, v3}, Landroid/view/View;->setLayoutParams(Landroid/view/ViewGroup$LayoutParams;)V

        add-int/lit8 v2, v2, 0x1

        goto :goto_79

        :cond_90
        :goto_90
        return-void
    .end method

    .method private toast(Ljava/lang/String;)V
        .locals 2

        iget-object v0, p0, Lorg/redgreenbox/vkpatch/injected/VideoDownload;->context:Landroid/content/Context;

        const/4 v1, 0x0

        invoke-static {v0, p1, v1}, Landroid/widget/Toast;->makeText(Landroid/content/Context;Ljava/lang/CharSequence;I)Landroid/widget/Toast;

        move-result-object p1

        invoke-virtual {p1}, Landroid/widget/Toast;->show()V

        return-void
    .end method


    # virtual methods
    # Enqueue just the selected HTTPS MP4 with Android DownloadManager.
    .method public onClick(Landroid/content/DialogInterface;I)V
        .locals 4

        :try_start_0
        iget-object p1, p0, Lorg/redgreenbox/vkpatch/injected/VideoDownload;->context:Landroid/content/Context;

        const-class v0, Landroid/app/DownloadManager;

        invoke-virtual {p1, v0}, Landroid/content/Context;->getSystemService(Ljava/lang/Class;)Ljava/lang/Object;

        move-result-object p1

        check-cast p1, Landroid/app/DownloadManager;

        if-nez p1, :cond_12

        const-string p1, "\u0421\u0438\u0441\u0442\u0435\u043c\u043d\u0430\u044f \u0441\u043b\u0443\u0436\u0431\u0430 \u0437\u0430\u0433\u0440\u0443\u0437\u043e\u043a \u043d\u0435\u0434\u043e\u0441\u0442\u0443\u043f\u043d\u0430"

        invoke-direct {p0, p1}, Lorg/redgreenbox/vkpatch/injected/VideoDownload;->toast(Ljava/lang/String;)V

        return-void

        :cond_12
        new-instance v0, Ljava/lang/StringBuilder;

        invoke-direct {v0}, Ljava/lang/StringBuilder;-><init>()V

        const-string v1, "VK-"

        invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;

        move-result-object v0

        iget-object v1, p0, Lorg/redgreenbox/vkpatch/injected/VideoDownload;->labels:Ljava/util/ArrayList;

        invoke-virtual {v1, p2}, Ljava/util/ArrayList;->get(I)Ljava/lang/Object;

        move-result-object v1

        invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/Object;)Ljava/lang/StringBuilder;

        move-result-object v0

        const-string v1, "-"

        invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;

        move-result-object v0

        invoke-static {}, Ljava/lang/System;->currentTimeMillis()J

        move-result-wide v1

        invoke-virtual {v0, v1, v2}, Ljava/lang/StringBuilder;->append(J)Ljava/lang/StringBuilder;

        move-result-object v0

        const-string v1, ".mp4"

        invoke-virtual {v0, v1}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;

        move-result-object v0

        invoke-virtual {v0}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;

        move-result-object v0

        new-instance v1, Landroid/app/DownloadManager$Request;

        iget-object v2, p0, Lorg/redgreenbox/vkpatch/injected/VideoDownload;->urls:Ljava/util/ArrayList;

        invoke-virtual {v2, p2}, Ljava/util/ArrayList;->get(I)Ljava/lang/Object;

        move-result-object p2

        check-cast p2, Landroid/net/Uri;

        invoke-direct {v1, p2}, Landroid/app/DownloadManager$Request;-><init>(Landroid/net/Uri;)V

        invoke-virtual {v1, v0}, Landroid/app/DownloadManager$Request;->setTitle(Ljava/lang/CharSequence;)Landroid/app/DownloadManager$Request;

        move-result-object p2

        const-string v1, "video/mp4"

        invoke-virtual {p2, v1}, Landroid/app/DownloadManager$Request;->setMimeType(Ljava/lang/String;)Landroid/app/DownloadManager$Request;

        move-result-object p2

        const/4 v1, 0x1

        invoke-virtual {p2, v1}, Landroid/app/DownloadManager$Request;->setNotificationVisibility(I)Landroid/app/DownloadManager$Request;

        move-result-object p2

        sget v2, Landroid/os/Build$VERSION;->SDK_INT:I

        const/16 v3, 0x1d

        if-ge v2, v3, :cond_6c

        iget-object v2, p0, Lorg/redgreenbox/vkpatch/injected/VideoDownload;->context:Landroid/content/Context;

        const-string v3, "android.permission.WRITE_EXTERNAL_STORAGE"

        invoke-virtual {v2, v3}, Landroid/content/Context;->checkSelfPermission(Ljava/lang/String;)I

        move-result v2

        if-eqz v2, :cond_6c

        goto :goto_6d

        :cond_6c
        const/4 v1, 0x0

        :goto_6d
        if-eqz v1, :cond_77

        iget-object v2, p0, Lorg/redgreenbox/vkpatch/injected/VideoDownload;->context:Landroid/content/Context;

        sget-object v3, Landroid/os/Environment;->DIRECTORY_DOWNLOADS:Ljava/lang/String;

        invoke-virtual {p2, v2, v3, v0}, Landroid/app/DownloadManager$Request;->setDestinationInExternalFilesDir(Landroid/content/Context;Ljava/lang/String;Ljava/lang/String;)Landroid/app/DownloadManager$Request;

        goto :goto_7c

        :cond_77
        sget-object v2, Landroid/os/Environment;->DIRECTORY_DOWNLOADS:Ljava/lang/String;

        invoke-virtual {p2, v2, v0}, Landroid/app/DownloadManager$Request;->setDestinationInExternalPublicDir(Ljava/lang/String;Ljava/lang/String;)Landroid/app/DownloadManager$Request;

        :goto_7c
        invoke-virtual {p1, p2}, Landroid/app/DownloadManager;->enqueue(Landroid/app/DownloadManager$Request;)J

        if-eqz v1, :cond_84

        const-string p1, "\u0417\u0430\u0433\u0440\u0443\u0437\u043a\u0430 \u043d\u0430\u0447\u0430\u043b\u0430\u0441\u044c \u0432 \u043f\u0430\u043f\u043a\u0443 \u043f\u0440\u0438\u043b\u043e\u0436\u0435\u043d\u0438\u044f"

        goto :goto_86

        :cond_84
        const-string p1, "\u0417\u0430\u0433\u0440\u0443\u0437\u043a\u0430 \u043d\u0430\u0447\u0430\u043b\u0430\u0441\u044c \u0432 \u043f\u0430\u043f\u043a\u0443 Download"

        :goto_86
        invoke-direct {p0, p1}, Lorg/redgreenbox/vkpatch/injected/VideoDownload;->toast(Ljava/lang/String;)V
        :try_end_89
        .catch Ljava/lang/RuntimeException; {:try_start_0 .. :try_end_89} :catch_8a

        goto :goto_90

        :catch_8a
        move-exception p1

        const-string p1, "\u041d\u0435 \u0443\u0434\u0430\u043b\u043e\u0441\u044c \u043d\u0430\u0447\u0430\u0442\u044c \u0437\u0430\u0433\u0440\u0443\u0437\u043a\u0443 MP4"

        invoke-direct {p0, p1}, Lorg/redgreenbox/vkpatch/injected/VideoDownload;->toast(Ljava/lang/String;)V

        :goto_90
        return-void
    .end method

    # Resolve the current video at tap time and respect its file download policy.
    .method public onClick(Landroid/view/View;)V
        .locals 13

        :try_start_0
        iget-object v0, p0, Lorg/redgreenbox/vkpatch/injected/VideoDownload;->fragment:Lcom/vk/video/ui/discovery/minimizable/VideoMinimizableDiscoveryFragment;

        invoke-virtual {v0}, Lcom/vk/video/ui/discovery/minimizable/VideoMinimizableDiscoveryFragment;->D9()Landroid/os/Parcelable;

        move-result-object v0

        check-cast v0, Lcom/vk/video/ui/discovery/minimizable/VideoMinimizableDiscoverySavedState;

        const/4 v1, 0x0

        if-eqz v0, :cond_17

        iget-object v2, v0, Lcom/vk/video/ui/discovery/minimizable/VideoMinimizableDiscoverySavedState;->a:Lcom/vk/video/ui/discovery/minimizable/player/controllers/MiniPlayerControllersWrapper$VideoInfo;

        if-nez v2, :cond_10

        goto :goto_17

        :cond_10
        iget-object v0, v0, Lcom/vk/video/ui/discovery/minimizable/VideoMinimizableDiscoverySavedState;->a:Lcom/vk/video/ui/discovery/minimizable/player/controllers/MiniPlayerControllersWrapper$VideoInfo;

        invoke-virtual {v0}, Lcom/vk/video/ui/discovery/minimizable/player/controllers/MiniPlayerControllersWrapper$VideoInfo;->f()Lcom/vk/dto/common/VideoFile;

        move-result-object v0

        goto :goto_18

        :cond_17
        :goto_17
        move-object v0, v1

        :goto_18
        if-nez v0, :cond_1c

        move-object v2, v1

        goto :goto_20

        :cond_1c
        invoke-interface {v0}, Lcom/vk/dto/common/VideoFile;->P3()Lcom/vk/dto/common/VideoCanDownload;

        move-result-object v2

        :goto_20
        sget-object v3, Lcom/vk/dto/common/VideoCanDownload;->FILE:Lcom/vk/dto/common/VideoCanDownload;

        if-eq v2, v3, :cond_2e

        sget-object v3, Lcom/vk/dto/common/VideoCanDownload;->CACHE_AND_FILE:Lcom/vk/dto/common/VideoCanDownload;

        if-eq v2, v3, :cond_2e

        const-string p1, "\u0414\u043b\u044f \u044d\u0442\u043e\u0433\u043e \u0432\u0438\u0434\u0435\u043e \u0441\u043a\u0430\u0447\u0438\u0432\u0430\u043d\u0438\u0435 \u0444\u0430\u0439\u043b\u0430 \u043d\u0435\u0434\u043e\u0441\u0442\u0443\u043f\u043d\u043e"

        invoke-direct {p0, p1}, Lorg/redgreenbox/vkpatch/injected/VideoDownload;->toast(Ljava/lang/String;)V

        return-void

        :cond_2e
        new-instance v2, Ljava/util/ArrayList;

        invoke-direct {v2}, Ljava/util/ArrayList;-><init>()V

        new-instance v3, Ljava/util/ArrayList;

        invoke-direct {v3}, Ljava/util/ArrayList;-><init>()V

        invoke-interface {v0}, Lcom/vk/dto/common/VideoFile;->q7()Lcom/vk/dto/common/VideoUrlStorage;

        move-result-object v0

        const/4 v4, 0x0

        if-eqz v0, :cond_c1

        invoke-static {}, Lcom/vk/dto/common/VideoUrl;->values()[Lcom/vk/dto/common/VideoUrl;

        move-result-object v5

        array-length v6, v5

        move v7, v4

        :goto_45
        if-ge v7, v6, :cond_c1

        aget-object v8, v5, v7

        invoke-virtual {v8}, Lcom/vk/dto/common/VideoUrl;->k()I

        move-result v9

        if-lez v9, :cond_be

        invoke-virtual {v8}, Lcom/vk/dto/common/VideoUrl;->name()Ljava/lang/String;

        move-result-object v10

        new-instance v11, Ljava/lang/StringBuilder;

        invoke-direct {v11}, Ljava/lang/StringBuilder;-><init>()V

        const-string v12, "URL_"

        invoke-virtual {v11, v12}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;

        move-result-object v11

        invoke-virtual {v11, v9}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;

        move-result-object v11

        invoke-virtual {v11}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;

        move-result-object v11

        invoke-virtual {v10, v11}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z

        move-result v10

        if-nez v10, :cond_6d

        goto :goto_be

        :cond_6d
        invoke-virtual {v0, v8}, Lcom/vk/dto/common/VideoUrlStorage;->x8(Lcom/vk/dto/common/VideoUrl;)Ljava/lang/String;

        move-result-object v8

        if-nez v8, :cond_74

        goto :goto_be

        :cond_74
        invoke-static {v8}, Landroid/net/Uri;->parse(Ljava/lang/String;)Landroid/net/Uri;

        move-result-object v8

        invoke-virtual {v8}, Landroid/net/Uri;->getPath()Ljava/lang/String;

        move-result-object v10

        const-string v11, "https"

        invoke-virtual {v8}, Landroid/net/Uri;->getScheme()Ljava/lang/String;

        move-result-object v12

        invoke-virtual {v11, v12}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z

        move-result v11

        if-eqz v11, :cond_be

        invoke-virtual {v8}, Landroid/net/Uri;->getHost()Ljava/lang/String;

        move-result-object v11

        if-eqz v11, :cond_be

        invoke-virtual {v8}, Landroid/net/Uri;->getUserInfo()Ljava/lang/String;

        move-result-object v11

        if-nez v11, :cond_be

        if-eqz v10, :cond_be

        sget-object v11, Ljava/util/Locale;->ROOT:Ljava/util/Locale;

        invoke-virtual {v10, v11}, Ljava/lang/String;->toLowerCase(Ljava/util/Locale;)Ljava/lang/String;

        move-result-object v10

        const-string v11, ".mp4"

        invoke-virtual {v10, v11}, Ljava/lang/String;->endsWith(Ljava/lang/String;)Z

        move-result v10

        if-nez v10, :cond_a5

        goto :goto_be

        :cond_a5
        new-instance v10, Ljava/lang/StringBuilder;

        invoke-direct {v10}, Ljava/lang/StringBuilder;-><init>()V

        invoke-virtual {v10, v9}, Ljava/lang/StringBuilder;->append(I)Ljava/lang/StringBuilder;

        move-result-object v9

        const-string v10, "p"

        invoke-virtual {v9, v10}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;

        move-result-object v9

        invoke-virtual {v9}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;

        move-result-object v9

        invoke-virtual {v2, v9}, Ljava/util/ArrayList;->add(Ljava/lang/Object;)Z

        invoke-virtual {v3, v8}, Ljava/util/ArrayList;->add(Ljava/lang/Object;)Z

        :cond_be
        :goto_be
        add-int/lit8 v7, v7, 0x1

        goto :goto_45

        :cond_c1
        invoke-virtual {v3}, Ljava/util/ArrayList;->isEmpty()Z

        move-result v0

        if-eqz v0, :cond_cd

        const-string p1, "\u0414\u043b\u044f \u044d\u0442\u043e\u0433\u043e \u0432\u0438\u0434\u0435\u043e \u043d\u0435\u0442 \u0434\u043e\u0441\u0442\u0443\u043f\u043d\u043e\u0433\u043e MP4"

        invoke-direct {p0, p1}, Lorg/redgreenbox/vkpatch/injected/VideoDownload;->toast(Ljava/lang/String;)V

        return-void

        :cond_cd
        new-instance v0, Landroid/app/AlertDialog$Builder;

        invoke-virtual {p1}, Landroid/view/View;->getContext()Landroid/content/Context;

        move-result-object p1

        invoke-direct {v0, p1}, Landroid/app/AlertDialog$Builder;-><init>(Landroid/content/Context;)V

        const-string p1, "\u041a\u0430\u0447\u0435\u0441\u0442\u0432\u043e MP4"

        invoke-virtual {v0, p1}, Landroid/app/AlertDialog$Builder;->setTitle(Ljava/lang/CharSequence;)Landroid/app/AlertDialog$Builder;

        move-result-object p1

        new-array v0, v4, [Ljava/lang/CharSequence;

        invoke-virtual {v2, v0}, Ljava/util/ArrayList;->toArray([Ljava/lang/Object;)[Ljava/lang/Object;

        move-result-object v0

        check-cast v0, [Ljava/lang/CharSequence;

        new-instance v4, Lorg/redgreenbox/vkpatch/injected/VideoDownload;

        iget-object v5, p0, Lorg/redgreenbox/vkpatch/injected/VideoDownload;->context:Landroid/content/Context;

        invoke-direct {v4, v1, v5, v2, v3}, Lorg/redgreenbox/vkpatch/injected/VideoDownload;-><init>(Lcom/vk/video/ui/discovery/minimizable/VideoMinimizableDiscoveryFragment;Landroid/content/Context;Ljava/util/ArrayList;Ljava/util/ArrayList;)V

        invoke-virtual {p1, v0, v4}, Landroid/app/AlertDialog$Builder;->setItems([Ljava/lang/CharSequence;Landroid/content/DialogInterface$OnClickListener;)Landroid/app/AlertDialog$Builder;

        move-result-object p1

        const/high16 v0, 0x1040000

        invoke-virtual {p1, v0, v1}, Landroid/app/AlertDialog$Builder;->setNegativeButton(ILandroid/content/DialogInterface$OnClickListener;)Landroid/app/AlertDialog$Builder;

        move-result-object p1

        invoke-virtual {p1}, Landroid/app/AlertDialog$Builder;->show()Landroid/app/AlertDialog;
        :try_end_f8
        .catch Ljava/lang/RuntimeException; {:try_start_0 .. :try_end_f8} :catch_f9

        goto :goto_ff

        :catch_f9
        move-exception p1

        const-string p1, "\u041d\u0435 \u0443\u0434\u0430\u043b\u043e\u0441\u044c \u043e\u0442\u043a\u0440\u044b\u0442\u044c \u0441\u043f\u0438\u0441\u043e\u043a \u0437\u0430\u0433\u0440\u0443\u0437\u043e\u043a"

        invoke-direct {p0, p1}, Lorg/redgreenbox/vkpatch/injected/VideoDownload;->toast(Ljava/lang/String;)V

        :goto_ff
        return-void
    .end method
    """# + "\n"
}
