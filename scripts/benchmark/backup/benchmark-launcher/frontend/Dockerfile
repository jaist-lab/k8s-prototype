FROM nginx:alpine

COPY public/index.html /usr/share/nginx/html/

# 非rootユーザーで実行
RUN addgroup -g 1000 -S appgroup && \
    adduser -u 1000 -S appuser -G appgroup && \
    chown -R appuser:appgroup /usr/share/nginx/html /var/cache/nginx /var/run /var/log/nginx

# 設定ファイルは ConfigMap から提供されるため削除
RUN rm /etc/nginx/conf.d/default.conf

USER appuser

EXPOSE 80

CMD ["nginx", "-g", "daemon off;"]
